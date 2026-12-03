//! Cross liquidation uses full current maintenance; virtual cash is never an input.
use crate::default::{portfolio_policy, MarketPolicy, PolicyHealth};
use crate::risk::{net_claim, Snapshot};
use crate::takeover::Receiver;
use crate::{bounded, Error, Position, Result, BPS, MAX_LOTS};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    Recovered,
    Flat,
    Transfer { market: u32, lots: i128 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Evaluation {
    pub health: PolicyHealth,
    pub action: Action,
}

/// All occupied financial slots and authenticated market policies, in market-ID order.
/// A limit bounds work. Only the quantity up to the first whole lot that restores
/// strictly positive maintenance can be taken at the current mark.
pub fn evaluate(
    cash: i128,
    reserved: i128,
    legs: &[(u32, Position, Snapshot)],
    policies: &[MarketPolicy],
    limit: i128,
) -> Result<Evaluation> {
    bounded(limit, 1, MAX_LOTS)?;
    let health = portfolio_policy(cash, reserved, legs, policies)?;
    let h = health.normal.surplus_bps;
    if h > 0 {
        return Ok(Evaluation {
            health,
            action: Action::Recovered,
        });
    }
    // Shared cash enters H once. It supplies no per-market priority or capital.
    let mut worst = None;
    for &(market, p, snapshot) in legs {
        if p.q == 0 {
            continue;
        }
        let relief = snapshot.price * snapshot.maintenance_bps;
        let contribution = net_claim(p, snapshot)? * BPS - p.q.abs() * relief;
        if worst.is_none_or(|(score, _, _, _)| contribution < score) {
            worst = Some((contribution, market, p.q, relief));
        }
    }
    let action = match worst {
        None => Action::Flat,
        Some((_, market, q, relief)) => {
            let cap = limit.min(q.abs());
            let lots = if relief == 0 {
                cap
            } else {
                cap.min((-h) / relief + 1)
            };
            Action::Transfer {
                market,
                lots: lots * q.signum(),
            }
        }
    };
    Ok(Evaluation { health, action })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Transfer {
    pub lots: i128,
    pub source_after: Position,
    pub receiver_after: Position,
    pub previous: PolicyHealth,
    pub next_normal_surplus_bps: i128,
    pub next_conservative_surplus_bps: i128,
}

/// Recompute authorization before each assignment. A separate full-account debt collection
/// settles actual cash by market ID. A marked transfer alone has T=S=X=0.
pub fn take(
    cash: i128,
    reserved: i128,
    legs: &[(u32, Position, Snapshot)],
    policies: &[MarketPolicy],
    expected_market: u32,
    limit: i128,
    receiver: Receiver,
    receiver_fraction: i128,
) -> Result<Transfer> {
    if reserved != 0 {
        return Err(Error::Restricted);
    }
    let Evaluation { health, action } = evaluate(cash, reserved, legs, policies, limit)?;
    let Action::Transfer { market, lots } = action else {
        return Err(Error::Restricted);
    };
    if market != expected_market {
        return Err(Error::Restricted);
    }
    let row = legs
        .binary_search_by_key(&market, |row| row.0)
        .map_err(|_| Error::IncompletePortfolio)?;
    let (_, position, snapshot) = legs[row];
    let source_after = position.fill(-lots, snapshot.price, snapshot.index)?;
    let receiver_after = receiver.accept(market, snapshot, lots, receiver_fraction)?;
    if net_claim(source_after, snapshot)? != net_claim(position, snapshot)?
        || source_after.q + receiver_after.q != position.q + receiver.position.q
        || source_after.q.abs() >= position.q.abs()
    {
        return Err(Error::Arithmetic);
    }
    let relief = lots.abs() * snapshot.price * snapshot.maintenance_bps;
    Ok(Transfer {
        lots,
        source_after,
        receiver_after,
        previous: health,
        next_normal_surplus_bps: health.normal.surplus_bps + relief,
        next_conservative_surplus_bps: health.conservative_surplus_bps + relief,
    })
}
