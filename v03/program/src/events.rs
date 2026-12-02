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
