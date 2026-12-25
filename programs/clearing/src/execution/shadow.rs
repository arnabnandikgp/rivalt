//! Private-bank writer for the recovery comparison. No instruction
//! consumes a register to authorize finance or to change restrictions.
use super::*;
use rivalt_v03_core::obligations::{
    live::{Record, Register},
    Layout,
};

struct Pending {
    index: usize,
    before: Record,
}

pub(super) struct Batch {
    layout: Layout,
    pending: Vec<Pending>,
}

impl Batch {
    pub(super) fn new(layout: &RiskLayout) -> Self {
        Self {
            layout: Layout {
                market: layout.market,
                shards: layout.shards,
            },
            pending: Vec::with_capacity(3),
        }
    }

    #[inline(never)]
    pub(super) fn capture(
        &mut self,
        accounts: &mut Accounts,
        address: Address,
        slot: &Slot,
        fraction: u64,
        cross: bool,
    ) -> Result<()> {
        let before = recovery::project(self.layout, address, slot, fraction, cross)?.record();
        let index = register_index(accounts, &before)?;
        require!(
            self.pending.len() < 3
                && !self
                    .pending
                    .iter()
                    .any(|p| p.before.address == before.address),
            Fault::Alias
        );
        self.pending.push(Pending { index, before });
        Ok(())
    }

    #[inline(never)]
    pub(super) fn commit(
        &self,
        accounts: &mut Accounts,
        address: Address,
        slot: &Slot,
        fraction: u64,
        cross: bool,
    ) -> Result<()> {
        let p = self
            .pending
            .iter()
            .find(|p| p.before.address == address.to_bytes())
            .ok_or(Fault::IncompletePortfolio)?;
        let after = recovery::project(self.layout, address, slot, fraction, cross)?.record();
        store(accounts, self.layout, p.index, p.before, after)
    }
}

fn register_index(accounts: &mut Accounts, before: &Record) -> Result<usize> {
    let pda = key(&[
        b"recovery_shadow",
        &before.market.to_le_bytes(),
        &before.shard.to_le_bytes(),
    ]);
    let index = accounts.lookup(pda, true, Fault::IncompletePortfolio)?;
    Ok(index)
}

#[inline(never)]
fn store(
    accounts: &mut Accounts,
    layout: Layout,
    index: usize,
    before: Record,
    after: Record,
) -> Result<()> {
    let v = &mut accounts.views[index];
    require!(
        v.is_writable() && !v.executable() && v.owner() == &ID,
        Fault::Version
    );
    let mut data = v.try_borrow_mut()?;
    // A previous leg in this instruction may have changed this same PDA.
    let state = Register::decode(layout, after.shard, &data).map_err(|_| Fault::Version)?;
    let directory = state.directory();
    require!(directory.incarnation == 1, Fault::Version);
    let result = state
        .replace(directory, Some(before), after)
        .map_err(|_| Fault::StaleMembership)?;
    if result != state {
        result.encode(&mut data).map_err(|_| Fault::Arithmetic)?;
    }
    Ok(())
}

/// An unchanged projection, including a pure cash movement, needs no
/// register lock. The old slot is always copied before the financial edit.
#[inline(never)]
pub(super) fn track(
    accounts: &mut Accounts,
    layout: &RiskLayout,
    address: Address,
    before: (&Slot, u64),
    after: (&Slot, u64),
    cross: bool,
) -> Result<()> {
    let layout = Layout {
        market: layout.market,
        shards: layout.shards,
    };
    let old = recovery::project(layout, address, before.0, before.1, cross)?.record();
    let new = recovery::project(layout, address, after.0, after.1, cross)?.record();
    if old == new || (!old.live() && !new.live()) {
        return Ok(());
    }
    let index = register_index(accounts, &old)?;
    store(accounts, layout, index, old, new)
}

/// The root is shared across markets. Its peer layout and market-specific
/// register must be resolved independently for each edited financial leg.
#[inline(never)]
pub(super) fn cross(
    accounts: &mut Accounts,
    domain: Address,
    address: Address,
    target: Option<&RiskLayout>,
    before: &Slot,
    after: &Slot,
) -> Result<()> {
    require!(before.market == after.market, Fault::Market);
    if before.financial()? == after.financial()?
        && before.generation == after.generation
        && before.reservations == after.reservations
        && before.order_count() == after.order_count()
    {
        return Ok(());
    }
    let peer: RiskLayout;
    let layout = match target {
        Some(l) if l.market == before.market => l,
        _ => {
            let (key, bump) =
                find_program_address(&[b"risk_layout", &before.market.to_le_bytes()], &ID);
            let idx = accounts.witness(key, Fault::IncompletePortfolio)?;
            peer = accounts.read(idx)?;
            require!(
                peer.version == VERSION
                    && peer.market == before.market
                    && peer.bump == bump
                    && peer.domain == domain,
                Fault::RiskLayout
            );
            &peer
        }
    };
    track(accounts, layout, address, (before, 0), (after, 0), true)
}
