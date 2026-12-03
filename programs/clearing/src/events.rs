use anchor_lang::prelude::*;

/// 0 deposit, 1 withdrawal, 2 isolated allocation/deallocation, 3 internal transfer.
#[event]
pub struct CustodyMovement {
    pub schema: u8,
    pub domain: Address,
    pub slot: u64,
    pub sequence: u64,
    pub kind: u8,
    pub owner: Address,
    pub source: Address,
    pub destination: Address,
    pub amount: u64,
    pub source_after: u64,
    pub destination_after: u64,
}

pub(crate) fn record_movement(
    kind: u8,
    domain: Address,
    owner: Address,
    source: Address,
    destination: Address,
    amount: u64,
    source_after: u64,
    destination_after: u64,
    sequence: u64,
) -> Result<()> {
    emit!(CustodyMovement {
        schema: super::VERSION,
        domain,
        slot: Clock::get()?.slot,
        sequence,
        kind,
        owner,
        source,
        destination,
        amount,
        source_after,
        destination_after
    });
    Ok(())
}

#[event]
pub struct MakerBudgetChanged {
    pub schema: u8,
    pub slot: u64,
    pub domain: Address,
    pub market: u32,
    pub lane: Address,
    pub position: Address,
    pub sequence: u64,
    pub risk_revision: u64,
    pub active: u8,
    pub base_limit: u64,
    pub reserved_base: u64,
    pub committed_cash: u64,
    pub market_assigned: u64,
}

pub(crate) fn record_budget(
    domain: Address,
    lane: &BorshAccount<super::MakerLane>,
    budget: &BorshAccount<super::ExposureBudget>,
    cash: u64,
) -> Result<()> {
    emit!(MakerBudgetChanged {
        schema: super::VERSION,
        slot: Clock::get()?.slot,
        domain,
        market: lane.market,
        lane: *lane.address(),
        position: lane.position,
        sequence: lane.sequence,
        risk_revision: budget.risk_revision,
        active: lane.active,
        base_limit: lane.base_limit,
        reserved_base: lane.reserved_base,
        committed_cash: cash,
        market_assigned: budget.assigned
    });
    Ok(())
}

#[event]
pub struct WithdrawalCollection {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub account: Address,
    pub sequence: u64,
    pub atoms: u64,
    pub lots: i64,
    pub basis: i128,
    pub trading_before: i128,
    pub funding_before: i128,
    pub checkpoint_before: i128,
    pub checkpoint_after: i128,
    pub pool_credit: u128,
    pub dust_credit: u128,
    pub pool_after: u128,
    pub dust_after: u128,
}
