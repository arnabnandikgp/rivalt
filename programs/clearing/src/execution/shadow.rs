//! Private-bank writer for the recovery comparison. No instruction
//! consumes a register to authorize finance or to change restrictions.
use super::*;
use rivalt_v03_core::obligations::{
    live::{Record, Register},
    Contribution as Item, Layout,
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

    pub(super) fn capture_position(
        &mut self,
        accounts: &mut Accounts,
        position: &BorshAccount<Isolated>,
    ) -> Result<()> {
        self.capture(
            accounts,
            *position.address(),
            &position.core,
            position.fraction(),
            false,
        )
    }

    pub(super) fn commit_position(
        &self,
        accounts: &mut Accounts,
        position: &BorshAccount<Isolated>,
    ) -> Result<()> {
        self.commit(
            accounts,
            *position.address(),
            &position.core,
            position.fraction(),
            false,
        )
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
            peer = peer_layout(accounts, domain, before.market)?;
            &peer
        }
    };
    track(accounts, layout, address, (before, 0), (after, 0), true)
}

#[inline(never)]
pub(super) fn peer_layout(
    accounts: &mut Accounts,
    domain: Address,
    market: u32,
) -> Result<RiskLayout> {
    let (key, bump) = find_program_address(&[b"risk_layout", &market.to_le_bytes()], &ID);
    let idx = accounts.witness(key, Fault::IncompletePortfolio)?;
    let peer: RiskLayout = accounts.read(idx)?;
    require!(
        peer.version == VERSION
            && peer.market == market
            && peer.bump == bump
            && peer.domain == domain,
        Fault::RiskLayout
    );
    Ok(peer)
}

/// A receipt belongs to the frozen cell's shard. Its address is not a
/// position address. The last member does not retire the receipt until
/// the separate finalization instruction releases its reserves.
#[inline(never)]
pub(super) fn receipt(
    accounts: &mut Accounts,
    layout: &RiskLayout,
    address: Address,
    origin: &collective::ReceiptKey,
    opening: bool,
) -> Result<()> {
    require!(
        origin.risk_shard < layout.shards && origin.incarnation == 1,
        Fault::RiskLayout
    );
    let empty = Record {
        address: address.to_bytes(),
        market: layout.market,
        shard: origin.risk_shard,
        generation: origin.generation,
        value: Item::EMPTY,
    };
    let live = Record {
        value: Item::RECEIPT,
        ..empty
    };
    let (before, after) = if opening {
        (empty, live)
    } else {
        (live, empty)
    };
    let index = register_index(accounts, &before)?;
    store(
        accounts,
        Layout {
            market: layout.market,
            shards: layout.shards,
        },
        index,
        before,
        after,
    )
}
/// Runs only during the immutable layout's init instruction. A financial
/// writer can never initialize, import or reset a register on first use.
#[inline(never)]
pub(crate) fn initialize(ctx: &mut Context<ConfigureRiskLayout>) -> Result<()> {
    let mut views = ctx.remaining_accounts()?;
    let a = &ctx.accounts;
    let layout = Layout {
        market: a.layout.market,
        shards: a.layout.shards,
    };
    require!(
        views.len() == usize::from(layout.shards),
        Fault::IncompletePortfolio
    );
    let mid = layout.market.to_le_bytes();
    for (shard, view) in (0..layout.shards).zip(&mut views) {
        let ordinal = shard.to_le_bytes();
        let (expected, bump) = find_program_address(&[b"recovery_shadow", &mid, &ordinal], &ID);
        require!(
            *view.address() == expected
                && view.is_writable()
                && !view.executable()
                && view.owner() == a.system_program.address()
                && view.data_len() == 0,
            Fault::RiskLayout
        );
        anchor_lang::cpi::create_account_signed(
            a.governance.account(),
            view,
            Register::LEN,
            &ID,
            &[b"recovery_shadow", &mid, &ordinal, &[bump]],
        )?;
        require!(view.owner() == &ID, Fault::Version);
        let mut data = view.try_borrow_mut()?;
        Register::new(layout, shard, 1)
            .and_then(|empty| empty.encode(&mut data))
            .map_err(|_| Fault::RiskLayout)?;
    }
    Ok(())
}
