//! Fixed-size, read-only route computation for the signed cost fixtures.
//! Small Q permits exact enumeration. Never dispatches a release instruction.
use super::*;
use rivalt_v03_core::routing::{Candidate, Execution};

pub fn candidate(id: u32) -> Candidate {
    Candidate {
        id,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    }
}
pub fn better<const N: usize>(
    buy: bool,
    net: u64,
    lots: [u64; N],
    old_net: u64,
    old: [u64; N],
) -> bool {
    if net != old_net {
        return if buy { net < old_net } else { net > old_net };
    }
    let used = lots.map(|v| v != 0);
    let other = old.map(|v| v != 0);
    let n = used.iter().filter(|v| **v).count();
    let m = other.iter().filter(|v| **v).count();
    if n != m {
        return n < m;
    }
    if used != other {
        return used > other;
    }
    lots > old
}

pub fn conserve<const N: usize>(
    p: Participant<'_>,
    makers: [Participant<'_>; N],
    fills: &Fills<N>,
    market: u32,
) -> Result<()> {
    let mut exposure = 0;
    let mut claim_delta = 0;
    let mut cash_delta = i128::from(fills.totals.fee_atoms);
    let mut account = |p: Participant<'_>, f: Fill| -> Result<()> {
        let &(_, old, m) = p
            .legs
            .iter()
            .find(|r| r.0 == market)
            .ok_or(Error::IncompletePortfolio)?;
        exposure += f.position.q - old.q;
        claim_delta += net(f.position, m) - net(old, m);
        cash_delta += i128::from(f.cash) - i128::from(p.cash);
        Ok(())
    };
    account(p, fills.trader)?;
    for (p, fill) in makers.into_iter().zip(fills.makers) {
        if let Some(f) = fill {
            account(p, f)?
        }
    }
    if (exposure, claim_delta, cash_delta) != (0, 0, 0) {
        return Err(Error::Arithmetic);
    }
    Ok(())
}

#[derive(Debug, Default, Clone, Copy)]
pub struct Outcome {
    pub first_lots: u64,
    pub gross: u64,
    pub fee: u64,
    pub net: u64,
    pub counts: Counts,
    pub feasible: u32,
    pub pruned: u32,
}

/// Identical economics for all four sources. Zero gross is the authenticated Unavailable sentinel.
#[inline(never)]
pub fn compute(
    prices: [[u64; 4]; 2],
    buy: bool,
    n: usize,
    seed: u8,
    all_in: u64,
    max_fee: u64,
    full: bool,
) -> Result<Outcome> {
    run_fixture(prices, buy, n, seed, all_in, max_fee, full, false)
}

#[inline(never)]
pub fn run_fixture(
    prices: [[u64; 4]; 2],
    buy: bool,
    n: usize,
    seed: u8,
    all_in: u64,
    max_fee: u64,
    full: bool,
    classification_only: bool,
) -> Result<Outcome> {
    if ![1, 4, 8, 16].contains(&n) {
        return Err(Error::Bounds);
    }
    let snap = Snapshot {
        price: 1000 * SCALE + crate_quantum(seed),
        index: i128::from(seed),
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let short = Position::default().fill(-4, 1000 * SCALE, 0)?;
    let long = Position::default().fill(2, 1000 * SCALE, 0)?;
    let mut rows = Vec::with_capacity(n);
    rows.push((0, short, snap));
    for id in 1..n {
        let mut other = Position::default();
        if id % 3 != 0 {
            other = other.fill(if id % 2 == 0 { 1 } else { -1 }, 1000 * SCALE, 0)?;
        }
        other.trading = (id as i128 - 5) * SCALE / 7;
        rows.push((id as u32, other, snap));
    }
    let lane = [(0, long, snap)];
    let trader = Participant {
        id: [0; 32],
        cash: 20000 + u64::from(seed),
        reserved: 123,
        extra_risk_reservation: 3,
        funded_fraction: 0,
        restricted_markets: &[],
        base_limit: 12,
        legs: &rows,
    };
    let makers = [1, 2].map(|id| Participant {
        id: [id; 32],
        legs: &lane,
        cash: 2000,
        base_limit: if id == 1 { 4 } else { 5 },
        funded_fraction: (SCALE / 3) as u64,
        reserved: 19,
        extra_risk_reservation: 0,
        ..trader
    });
    let limits = Limits {
        candidates: [candidate(1), candidate(2)],
        buy,
        quantity: 4,
        all_in,
        max_fee,
        execution: Execution::Best,
    };
    search(prices, limits, trader, makers, full, classification_only)
}
#[inline(never)]
fn whole(
    limits: &Limits<2>,
    quotes: [Quote; 2],
    trader: Participant,
    makers: [Participant; 2],
) -> Result<Box<Fills<2>>> {
    plan_route(0, 200, limits, quotes, trader, makers).map(Box::new)
}
#[inline(never)]
fn search(
    prices: [[u64; 4]; 2],
    limits: Limits<2>,
    trader: Participant,
    makers: [Participant; 2],
    full: bool,
    classification_only: bool,
) -> Result<Outcome> {
    let buy = limits.buy;
    let stress = 200;
    // Heap the portfolios to keep the on-chain frame bounded.
    let mut cache = if full {
        None
    } else {
        Some(Box::new(Evaluator::new(0, stress, limits, trader, makers)))
    };
    // If integrity is uncertain, defer the allocation to the authoritative planner.
    let domains = cache.as_ref().and_then(|c| c.verified_domains());
    if !full && domains.is_none() {
        return Err(Error::IncompletePortfolio);
    }
    let mut best = None;
    let mut full_winner = None;
    let mut out = Outcome::default();
    for left in 0..=4 {
        let lots = [left, 4 - left];
        if !full
            && lots.iter().enumerate().any(|(i, &q)| {
                q > 0
                    && !domains
                        .as_ref()
                        .and_then(|d| d[i])
                        .is_some_and(|(lo, hi)| (lo..=hi).contains(&q))
            })
        {
            out.pruned += 1;
            continue;
        }
        let quotes = core::array::from_fn(|i| Quote {
            candidate: limits.candidates[i],
            live: true,
            lots: lots[i],
            gross_atoms: if lots[i] == 0 {
                0
            } else {
                prices[i][lots[i] as usize - 1]
            },
        });
        if quotes.iter().any(|q| q.lots > 0 && q.gross_atoms == 0) {
            continue;
        }
        let mut plan = None;
        let result = if let Some(c) = cache.as_mut() {
            c.check(quotes)
        } else {
            out.counts.materializations += 1;
            whole(&limits, quotes, trader, makers).map(|f| {
                let t = f.totals;
                plan = Some(f);
                t
            })
        };
        match result {
            Ok(t) => {
                out.feasible += 1;
                if classification_only {
                    continue;
                }
                if best.is_none()
                    || better(
                        buy,
                        t.all_in_atoms,
                        lots,
                        out.net,
                        [out.first_lots, 4 - out.first_lots],
                    )
                {
                    out.first_lots = left;
                    out.gross = t.gross_atoms;
                    out.fee = t.fee_atoms;
                    out.net = t.all_in_atoms;
                    best = Some(quotes);
                    full_winner = plan;
                }
            }
            Err(Error::Debt | Error::Minimum | Error::Bounds) => {}
            Err(e) => return Err(e),
        }
    }
    if classification_only {
        if let Some(c) = cache {
            out.counts = c.counts;
        }
        return Ok(out);
    }
    let quotes = best.ok_or(Error::Minimum)?;
    let winner = if let Some(c) = cache.as_mut() {
        let f = whole(&limits, quotes, trader, makers)?;
        c.counts.materializations += 1;
        out.counts = c.counts;
        f
    } else {
        full_winner.ok_or(Error::Arithmetic)?
    };
    if (
        winner.totals.gross_atoms,
        winner.totals.fee_atoms,
        winner.totals.all_in_atoms,
    ) != (out.gross, out.fee, out.net)
    {
        return Err(Error::Arithmetic);
    }
    conserve(trader, makers, &winner, 0)?;
    Ok(out)
}
fn crate_quantum(seed: u8) -> i128 {
    i128::from(seed) * rivalt_v03_core::PRICE_QUANTUM
}
