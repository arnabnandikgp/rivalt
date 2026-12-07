use anchor_lang::prelude::*;

/// Fresh deployments bind all clearing-owned accounts, events and signed intents to this revision.
pub const VERSION: u8 = if cfg!(feature = "local-unified") {
    7
} else if cfg!(feature = "local-durable-intents") {
    6
} else if cfg!(feature = "local-cross-sessions") {
    5
} else if cfg!(feature = "local-cohort-pages") {
    4
} else if cfg!(feature = "local-exact-lane-cash") {
    3
} else if cfg!(feature = "local-fine-funding") {
    2
} else {
    1
};
pub const CASH_VERSION: u8 = if cfg!(feature = "local-unified") {
    7
} else if cfg!(feature = "local-cohort-pages") {
    6
} else if cfg!(feature = "local-exact-lane-cash") {
    5
} else if cfg!(feature = "local-fine-funding") {
    4
} else {
    3
};
pub const CAPACITY: usize = 16;
pub const MAX_ATOMS: u64 = 1_000_000_000_000_000;
pub const LOCAL_GOV: Address =
    Address::from_str_const("BKAB7hYwPHfRpY9VbMnygeiKTeM7EhLEZYiufujUgRsJ");

#[account(borsh)]
#[derive(InitSpace)]
pub struct Protocol {
    pub version: u8,
    pub bump: u8,
    pub governance: Address,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Domain {
    pub version: u8,
    pub bump: u8,
    pub id: u16,
    pub mint: Address,
    pub vault: Address,
    pub vault_bump: u8,
    pub signer_bump: u8,
    pub next_market: u32,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct CashLedger {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub shard: u16,
    // In cash schema 7 this is the sum of participant cash and unposted trading fees.
    // Only a verified participant balance or funded reserve can authorize a debit.
    pub active_atoms: u64,
    pub fee_atoms: u64,
    /// Physical atoms allocated to settlement shards, including their fractional dust.
    pub settlement_atoms: u64,
    pub sequence: u64,
}
impl CashLedger {
    pub(crate) fn allocated(&self) -> Result<u64> {
        self.active_atoms
            .checked_add(self.fee_atoms)
            .and_then(|v| v.checked_add(self.settlement_atoms))
            .filter(|v| *v <= MAX_ATOMS)
            .ok_or(crate::Fault::Backing.into())
    }
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Market {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub id: u32,
    pub cross_eligible: u8,
    pub risk_feed: Address,
    pub initial_bps: u16,
    pub maintenance_bps: u16,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct MarketState {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub revision: u64,
    /// 0 pending, 1 preactivation halt, 2 active, 3 postactivation halt.
    pub status: u8,
}

#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, IdlType, Clone, Copy, Default)]
pub struct Slot {
    pub market: u32,
    pub q: i64,
    pub basis: i128,
    pub checkpoint: i128,
    pub trading: i128,
    pub funding: i128,
    pub generation: u64,
    pub reservations: u64,
    #[cfg(feature = "local-durable-intents")]
    pub open_orders: u32,
}
impl Slot {
    pub fn has_orders(&self) -> bool {
        #[cfg(feature = "local-durable-intents")]
        {
            self.open_orders != 0
        }
        #[cfg(not(feature = "local-durable-intents"))]
        {
            false
        }
    }
    pub(crate) fn adjust_orders(&mut self, opened: bool, closed: bool) -> Result<()> {
        #[cfg(feature = "local-durable-intents")]
        {
            self.open_orders = self
                .open_orders
                .checked_sub(u32::from(closed))
                .and_then(|n| n.checked_add(u32::from(opened)))
                .ok_or(crate::Fault::Arithmetic)?;
            Ok(())
        }
        #[cfg(not(feature = "local-durable-intents"))]
        {
            let _ = (opened, closed);
            Err(crate::Fault::Profile.into())
        }
    }
    pub(crate) fn flat_without_liabilities(&self) -> bool {
        self.q == 0
            && self.basis == 0
            && self.checkpoint == 0
            && self.trading >= 0
            && self.funding >= 0
            && self.reservations == 0
            && !self.has_orders()
    }
    pub fn clear(&self) -> bool {
        self.q == 0
            && self.basis == 0
            && self.checkpoint == 0
            && self.trading == 0
            && self.funding == 0
            && self.reservations == 0
            && !self.has_orders()
    }
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Margin {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub owner: Address,
    pub id: u32,
    pub mode: u8,
    pub kind: u8,
    pub home_shard: u16,
    pub closed: u8,
    pub cash: u64,
    pub reserved: u64,
    pub children: u16,
    pub sequence: u64,
    pub delegate: Address,
    pub delegate_expiry: i64,
    pub delegate_flags: u8,
    #[max_len(16)]
    pub slots: Vec<Slot>,
    #[cfg(feature = "local-cross-sessions")]
    pub liquidation_session: u64,
}
impl Margin {
    pub(crate) fn active_session(&self) -> u64 {
        #[cfg(feature = "local-cross-sessions")]
        {
            self.liquidation_session
        }
        #[cfg(not(feature = "local-cross-sessions"))]
        {
            0
        }
    }
    pub(crate) fn set_session(&mut self, id: u64) -> Result<()> {
        #[cfg(feature = "local-cross-sessions")]
        {
            self.liquidation_session = id;
        }
        #[cfg(not(feature = "local-cross-sessions"))]
        require!(id == 0, crate::Fault::Profile);
        Ok(())
    }
    pub fn clear(&self) -> bool {
        self.closed == 0
            && self.active_session() == 0
            && self.reserved == 0
            && self.slots.iter().all(Slot::clear)
    }
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Isolated {
    pub version: u8,
    pub bump: u8,
    pub margin: Address,
    pub sub_id: u16,
    pub closed: u8,
    pub cash: u64,
    pub core: Slot,
    #[cfg(feature = "local-exact-lane-cash")]
    pub funded_remainder: u64,
}

impl Isolated {
    pub(crate) fn fraction(&self) -> u64 {
        #[cfg(feature = "local-exact-lane-cash")]
        {
            self.funded_remainder
        }
        #[cfg(not(feature = "local-exact-lane-cash"))]
        {
            0
        }
    }
    pub(crate) fn set_fraction(&mut self, fraction: u64) -> Result<()> {
        require!(
            i128::from(fraction) < rivalt_v03_core::SCALE,
            crate::Fault::Backing
        );
        #[cfg(feature = "local-exact-lane-cash")]
        {
            self.funded_remainder = fraction;
        }
        #[cfg(not(feature = "local-exact-lane-cash"))]
        require!(fraction == 0, crate::Fault::Version);
        Ok(())
    }
    pub(crate) fn funded_units(&self) -> Result<i128> {
        rivalt_v03_core::risk::funded_units(self.cash.into(), self.fraction().into())
            .map_err(|_| crate::Fault::Backing.into())
    }
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Role {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub key: Address,
    pub market: u32,
    pub tag: u8,
    pub expiry: i64,
    pub enabled: u8,
}
