//! The full isolated pair in §7.1. The caller authenticates the emergency authority,
//! identity, market, generations and named capacity before committing this plan.
use crate::risk::{net_claim, Snapshot};
use crate::settlement::ClaimsDelta;
use crate::{bounded, Error, Position, Result, MAX_CASH, MAX_PRICE, PRICE_QUANTUM, SCALE};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct FullPair {
    pub closed_lots: i128,
    pub aggregate_notional: i128,
    pub sacrificed_profit: i128,
    pub opposite_after: Position,
    pub collected_units: i128,
    pub pool_after: i128,
    pub journal: ClaimsDelta,
}

/// Both executions use one exact aggregate amount. The price implied by dividing it
/// by the quantity is never represented or passed through ordinary fill rounding.
fn close(position: Position, index: i128, gross: i128) -> Result<Position> {
    let funded = position.realize_funding(index)?;
    Position {
        trading: funded.trading + position.q.signum() * gross - position.basis,
        funding: funded.funding,
        ..Position::default()
    }
    .validate()
    .map(Position::net_realized)
}

/// All amounts are exact internal quote units, including previously funded lane fractions.
/// Only the distressed account's committed funds move. The opposite account's remaining
/// positive claim is still unpaid. This calculation assumes a policy-eligible, isolated,
/// unreserved pair. Net opposing profit is also required as a financial upper bound.
pub fn full_pair(
    snapshot: Snapshot,
    distressed: Position,
    distressed_units: i128,
    opposite: Position,
    pool_units: i128,
) -> Result<FullPair> {
    snapshot.validate()?;
    bounded(distressed_units, 0, MAX_CASH * SCALE)?;
    bounded(pool_units, 0, MAX_CASH * SCALE)?;
    let source_claim = net_claim(distressed, snapshot)?;
    let opposite_claim = net_claim(opposite, snapshot)?;
    let equity = distressed_units + source_claim;
    // A worse execution price can consume current open trading profit only.
    // Already-earned trading or funding credit cannot make an unprofitable exposure eligible.
    let current_profit = opposite.open(snapshot.price)?;
    if distressed.q == 0
        || opposite.q != -distressed.q
        || equity >= 0
        || current_profit < -equity
        || opposite_claim < -equity
    {
        return Err(Error::Restricted);
    }
    let lots = distressed.q.abs();
    let signed_notional = distressed.q * snapshot.price - equity;
    let gross = bounded(
        distressed.q.signum() * signed_notional,
        lots * PRICE_QUANTUM,
        lots * MAX_PRICE,
    )?;
    let source_flat = close(distressed, snapshot.index, gross)?;
    let opposite_after = close(opposite, snapshot.index, gross)?;
    let residual_claim = opposite_after.trading + opposite_after.funding;
    if source_flat.trading + source_flat.funding != -distressed_units
        || residual_claim != opposite_claim + equity
        || residual_claim < 0
    {
        return Err(Error::Arithmetic);
    }
    // At the common mark the paired close only reallocates profit. Collecting
    // the exact remaining source debt extinguishes it without an external posting.
    let pool_after = bounded(pool_units + distressed_units, 0, MAX_CASH * SCALE)?;
    let journal = ClaimsDelta::checked(
        residual_claim - opposite_claim - source_claim,
        pool_after - pool_units,
        0,
    )?;
    Ok(FullPair {
        closed_lots: lots,
        aggregate_notional: gross,
        sacrificed_profit: -equity,
        opposite_after,
        collected_units: distressed_units,
        pool_after,
        journal,
    })
}
