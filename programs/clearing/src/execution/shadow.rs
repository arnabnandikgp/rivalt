//! Private-bank writer for the fill and ADL comparison. No instruction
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
        let pda = key(&[
            b"recovery_shadow",
            &before.market.to_le_bytes(),
            &before.shard.to_le_bytes(),
        ]);
        let index = accounts.lookup(pda, true, Fault::IncompletePortfolio)?;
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
        let v = &mut accounts.views[p.index];
        require!(
            v.is_writable() && !v.executable() && v.owner() == &ID,
            Fault::Version
        );
        let mut data = v.try_borrow_mut()?;
        // A previous leg in this instruction may have changed this same PDA.
        let state =
            Register::decode(self.layout, after.shard, &data).map_err(|_| Fault::Version)?;
        let directory = state.directory();
        require!(directory.incarnation == 1, Fault::Version);
        let result = state
            .replace(directory, Some(p.before), after)
            .map_err(|_| Fault::StaleMembership)?;
        if result != state {
            result.encode(&mut data).map_err(|_| Fault::Arithmetic)?;
        }
        Ok(())
    }
}
