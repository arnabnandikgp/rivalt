//! Read-only preview of two known negative-equity transfers per market.
//! No draw or lane reservation is committed. Recompute after each landing.
use crate::{
    default::{MarketPolicy, SettlementStatus},
    resolution::InsuranceBalances,
    risk::{portfolio_funded, Snapshot},
    takeover::{value_funded, ExitNotice, Receiver},
    Error, Position, Result, SCALE,
};

pub type Key = [u8; 32];

#[derive(Clone, Copy, Debug)]
pub struct Lane {
    pub position: Key,
    pub market: u32,
    pub receiver: Receiver,
    pub fraction: i128,
    pub notice: ExitNotice,
}

#[derive(Clone, Copy, Debug)]
pub struct Loss {
    pub account: Key,
    pub position: Position,
    pub funded_units: i128,
    pub snapshot: Snapshot,
    pub time: i64,
}

pub struct Book<'a> {
    pub vault: Key,
    pub policy: MarketPolicy,
    pub insurance: InsuranceBalances,
    pub finalized_epoch: u64,
    pub lanes: &'a [Lane],
    pub losses: [Loss; 2],
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Preview {
    pub assignments: [Option<Key>; 2],
    pub drawn_atoms: i128,
    pub remaining_drawable_atoms: i128,
    pub unassigned_lots: i128,
    pub uncovered_units: i128,
    /// Worst assigned receiver at the second mark, including receivers under notice.
    pub lowest_surplus_bps: Option<i128>,
}

fn preview(b: &Book<'_>) -> Result<Preview> {
    let market = b.policy.validate()?.market;
    let [first, second] = b.losses;
    if b.insurance.market != market
        || b.policy.status != SettlementStatus::Normal
        || first.time < 0
        || second.time < first.time
    {
        return Err(Error::Restricted);
    }
    let drawable = b.insurance.drawable_atoms(b.finalized_epoch)?;
    for lane in b.lanes {
        let r = lane.receiver;
        r.position.validate()?;
        crate::bounded(r.committed_cash, 0, crate::MAX_CASH)?;
        crate::bounded(r.reserved_cash, 0, r.committed_cash)?;
        crate::bounded(lane.fraction, 0, SCALE - 1)?;
        crate::bounded(r.max_base, 1, crate::MAX_LOTS)?;
        crate::bounded(r.reserved_base, 0, r.max_base)?;
        crate::bounded(r.stress_atoms, 0, crate::MAX_CASH)?;
    }
    let mut deficits = [0; 2];
    for (i, loss) in b.losses.iter().enumerate() {
        let health = portfolio_funded(
            loss.funded_units,
            0,
            &[(market, loss.position, loss.snapshot)],
        )?;
        if loss.position.q == 0 || health.equity >= 0 {
            return Err(Error::Restricted);
        }
        deficits[i] = -health.equity;
    }
    let mut best = None;
    // Enumerate actual feasible assignments, including leaving the second
    // obligation unassigned. Preserve the first incident's priority.
    let n = b.lanes.len();
    for i in 0..=n {
        for j in 0..=n {
            if (i == n && j != n) || (i == j && i != n) {
                continue;
            }
            let mut insurance = b.insurance;
            let mut assignments = [None; 2];
            let mut worst = None::<i128>;
            let mut stranded = 0;
            let mut uncovered = 0;
            let mut valid = true;
            for (k, index) in [i, j].into_iter().enumerate() {
                let loss = b.losses[k];
                let Some(lane) = b.lanes.get(index) else {
                    stranded += loss.position.q.abs();
                    uncovered += deficits[k];
                    continue;
                };
                if !lane.notice.accepts_new_takeover(loss.time)
                    || insurance.drawable_atoms(b.finalized_epoch)? * SCALE < deficits[k]
                {
                    valid = false;
                    break;
                }
                let plan = match value_funded(
                    market,
                    loss.snapshot,
                    loss.position,
                    loss.funded_units,
                    0,
                    lane.receiver,
                    lane.fraction,
                ) {
                    Ok(plan) => plan,
                    Err(Error::Bounds | Error::Minimum) => {
                        valid = false;
                        break;
                    }
                    Err(e) => return Err(e),
                };
                let health = portfolio_funded(
                    lane.receiver.committed_cash * SCALE + lane.fraction,
                    lane.receiver.reserved_cash,
                    &[(market, plan.receiver_after, second.snapshot)],
                )?;
                if health.surplus_bps <= 0 {
                    valid = false;
                    break;
                }
                worst = Some(worst.map_or(health.surplus_bps, |v| v.min(health.surplus_bps)));
                insurance = plan
                    .insure(b.policy, insurance, 0, b.finalized_epoch)?
                    .settled;
                assignments[k] = Some(lane.position);
            }
            if !valid {
                continue;
            }
            let preview = Preview {
                assignments,
                drawn_atoms: b.insurance.insurance_tokens - insurance.insurance_tokens,
                remaining_drawable_atoms: insurance.drawable_atoms(b.finalized_epoch)?,
                lowest_surplus_bps: worst,
                unassigned_lots: stranded,
                uncovered_units: uncovered,
            };
            let rank = (
                assignments.iter().flatten().count(),
                worst,
                std::cmp::Reverse(assignments),
            );
            if best.as_ref().is_none_or(|(old, _)| rank > *old) {
                best = Some((rank, preview));
            }
        }
    }
    let result = best.ok_or(Error::Restricted)?.1;
    if result.drawn_atoms + result.remaining_drawable_atoms > drawable {
        return Err(Error::Arithmetic);
    }
    Ok(result)
}

/// Exclusive canonical identifiers must come from a single bank snapshot.
/// The shared custody account is never counted as drawable insurance.
pub fn plan_capacity(books: &[Book<'_>]) -> Result<Vec<Preview>> {
    if books.is_empty() || books.len() > 2 {
        return Err(Error::Bounds);
    }
    let mut used = std::collections::BTreeSet::new();
    for (i, b) in books.iter().enumerate() {
        if b.lanes.len() > 32
            || books[..i]
                .iter()
                .any(|p| p.policy.market == b.policy.market)
            || b.lanes.iter().any(|l| l.market != b.policy.market)
        {
            return Err(Error::Bounds);
        }
        for id in std::iter::once(b.vault)
            .chain(b.losses.iter().map(|s| s.account))
            .chain(b.lanes.iter().map(|l| l.position))
        {
            if id == [0; 32] || !used.insert(id) {
                return Err(Error::Restricted);
            }
        }
    }
    books.iter().map(preview).collect()
}
