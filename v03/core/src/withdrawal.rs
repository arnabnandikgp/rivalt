//! Plan an ordinary withdrawal against the complete sorted portfolio before moving custody.
use crate::{
    bounded,
    risk::{portfolio, Snapshot},
    Error, Position, Result, MAX_CASH, SCALE,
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
    if rows.len() > 16 || rows.windows(2).any(|pair| pair[0].0 >= pair[1].0) {
        return Err(Error::IncompletePortfolio);
    }
    let mut available = cash;
    let mut collections = Vec::with_capacity(rows.len());
    let mut post = Vec::with_capacity(rows.len());
    for &(market, position, snapshot) in rows {
        snapshot.validate()?;
        let mut p = position.realize_funding(snapshot.index)?.net_realized();
        let debt = (-(p.trading + p.funding)).max(0);
        let fraction = debt % SCALE;
        let atoms = debt / SCALE + i128::from(fraction != 0);
        if atoms > available - reserved {
            return Err(Error::Debt);
        }
        available -= atoms;
        if debt != 0 {
            p.trading = 0;
            p.funding = 0;
        }
        post.push((market, p, snapshot));
        collections.push(Collection {
            market,
            position: p,
            atoms,
            pool_subatoms: debt,
            dust_subatoms: atoms * SCALE - debt,
        });
    }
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
