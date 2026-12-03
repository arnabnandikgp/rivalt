//! Plan an ordinary withdrawal against the complete sorted portfolio before moving custody.
use crate::{
    bounded,
    risk::{portfolio, Snapshot},
    Error, Position, Result, MAX_CASH,
};

#[derive(Debug)]
pub struct Collection {
    pub market: u32,
    pub position: Position,
    pub atoms: i128,
    pub pool_subatoms: i128,
    pub dust_subatoms: i128,
}

#[derive(Debug)]
pub struct Withdrawal {
    pub collections: Vec<Collection>,
    /// Funded balance after debt collection, before the external transfer.
    pub available_cash: i128,
}

pub fn plan(
    cash: i128,
    reserved: i128,
    amount: i128,
    rows: &[(u32, Position, Snapshot)],
) -> Result<Withdrawal> {
    bounded(cash, 0, MAX_CASH)?;
    bounded(reserved, 0, cash)?;
    bounded(amount, 1, cash - reserved)?;
    let (available, collections) = crate::settlement::collect_sorted(cash, reserved, rows, true)?;
    let post: Vec<_> = collections
        .iter()
        .zip(rows)
        .map(|(row, &(_, _, snap))| (row.market, row.position, snap))
        .collect();
    if amount > available - reserved
        || !portfolio(available - amount, reserved, &post)?.admits(0)?
    {
        return Err(Error::Minimum);
    }
    Ok(Withdrawal {
        collections,
        available_cash: available,
    })
}
