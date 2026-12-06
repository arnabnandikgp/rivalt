//! Research-only read-only admission over one fixed, authenticated account snapshot.
use rivalt_v03_core::{
    risk::{funded_units, portfolio_funded, Health, Snapshot},
    routing::{plan_route, Fill, Fills, Limits, Participant, Quote, RouteTotals},
    Error, Position, Result, BPS, MAX_LOTS, SCALE,
};

pub mod benchmark;
pub mod domain;
pub type Row = (u32, Position, Snapshot);

fn ceil_atoms(numerator: i128) -> i128 {
    let denominator = BPS * SCALE;
    numerator / denominator + i128::from(numerator % denominator != 0)
}

pub fn net(p: Position, m: Snapshot) -> i128 {
    p.q * m.price - p.basis + p.trading + p.funding + p.checkpoint - p.q * m.index
}

/// Necessary integer exposure bounds for one maker. No price, depth or IM inference.
/// Call only on validated inventory; Q can include a full reversal.
pub fn hard_domain(
    q: i128,
    limit: u64,
    buy: bool,
    restricted: bool,
    quantity: u64,
) -> Option<(u64, u64)> {
    let dir = if buy { -1 } else { 1 };
    let cap = i128::from(limit).min(MAX_LOTS);
    let lo = 1.max(-cap - dir * q);
    let mut hi = i128::from(quantity).min(cap - dir * q);
    if restricted {
        if q * dir >= 0 {
            return None;
        }
        hi = hi.min(q.abs());
    }
    (lo <= hi).then_some((lo as u64, hi as u64))
}

#[derive(Clone, Copy)]
pub struct Portfolio<'a> {
    p: Participant<'a>,
    target: Row,
    pub before: Health,
    initial_other: i128,
    claim: i128,
    withheld: i128,
    restricted_target: bool,
    policy_complete: bool,
}

impl<'a> Portfolio<'a> {
    pub fn prepare(p: Participant<'a>, market: u32) -> Result<Self> {
        let ix = p
            .legs
            .binary_search_by_key(&market, |r| r.0)
            .map_err(|_| Error::IncompletePortfolio)?;
        let before = portfolio_funded(
            funded_units(p.cash.into(), p.funded_fraction.into())?,
            p.reserved.into(),
            p.legs,
        )?;
        let target = p.legs[ix];
        let mut withheld = 0;
        let mut matched = 0;
        let mut initial_other = 0;
        for &(id, pos, m) in p.legs {
            if id != market {
                initial_other += pos.q.abs() * m.price * m.initial_bps;
            }
            if p.restricted_markets.contains(&id) {
                matched += 1;
                withheld += net(pos, m).max(0);
            }
        }
        Ok(Self {
            p,
            target,
            before,
            initial_other,
            claim: net(target.1, target.2),
            withheld,
            restricted_target: p.restricted_markets.contains(&market),
            policy_complete: matched == p.restricted_markets.len(),
        })
    }

    fn project(&self, delta: i128, gross: u64, fee: u64, new_q: i128) -> (i128, Health) {
        let (_, old, m) = self.target;
        let change = delta * m.price - delta.signum() * i128::from(gross) * SCALE;
        let claim = self.claim + change;
        let fee_units = i128::from(fee) * SCALE;
        let equity = self.before.equity + change - fee_units;
        let eligible = self.before.eligible + claim.min(0) - self.claim.min(0) - fee_units;
        let after = Health {
            equity,
            eligible,
            initial_atoms: ceil_atoms(self.initial_other + new_q.abs() * m.price * m.initial_bps),
            surplus_bps: self.before.surplus_bps + (change - fee_units) * BPS
                - (new_q.abs() - old.q.abs()) * m.price * m.maintenance_bps,
        };
        (claim, after)
    }

    pub fn plan(&self, delta: i128, gross: u64, fee: u64, stress_bps: u16) -> Result<Fill> {
        let (_, old, m) = self.target;
        let cash = self
            .p
            .cash
            .checked_sub(fee)
            .filter(|&c| c >= self.p.reserved)
            .ok_or(Error::Debt)?;
        // A net identity alone does not check realizable funding, coefficient bounds or reversal rounding.
        let position = old.fill_notional(delta, i128::from(gross) * SCALE, m.index)?;
        if position.q.abs() > i128::from(self.p.base_limit) {
            return Err(Error::Bounds);
        }
        let (claim, after) = self.project(delta, gross, fee, position.q);
        let reduces = old.q * position.q >= 0 && position.q.abs() < old.q.abs();
        let restricted = !self.p.restricted_markets.is_empty();
        if restricted && !reduces {
            return Err(Error::Minimum);
        }
        let stress = if reduces {
            0
        } else {
            ceil_atoms(position.q.abs() * m.price * i128::from(stress_bps))
        };
        if !after.admits(i128::from(self.p.extra_risk_reservation) + stress)? {
            if !reduces
                || after.surplus_bps < self.before.surplus_bps
                || after.equity.min(0) < self.before.equity.min(0)
                || after.eligible.min(0) < self.before.eligible.min(0)
            {
                return Err(Error::Minimum);
            }
            if restricted {
                if !self.policy_complete {
                    return Err(Error::IncompletePortfolio);
                }
                let movement = if self.restricted_target {
                    claim.max(0) - self.claim.max(0)
                } else {
                    0
                };
                let withheld_after = self.withheld + movement;
                if after.surplus_bps - withheld_after * BPS
                    < self.before.surplus_bps - self.withheld * BPS
                    || (after.equity - withheld_after).min(0)
                        < (self.before.equity - self.withheld).min(0)
                {
                    return Err(Error::Minimum);
                }
            }
        }
        Ok(Fill {
            position,
            cash,
            before: self.before,
            after,
        })
    }
}

#[derive(Default, Debug, Clone, Copy)]
pub struct Counts {
    pub maker_evaluations: u32,
    pub maker_hits: u32,
    pub trader_evaluations: u32,
    pub trader_hits: u32,
    pub materializations: u32,
}
#[derive(Clone, Copy)]
struct Point {
    quantity: i128,
    gross: u64,
    fee: u64,
    result: Result<()>,
}

struct Memo<'a> {
    portfolio: Result<Box<Portfolio<'a>>>,
    points: Vec<Point>,
}
impl<'a> Memo<'a> {
    #[inline(never)]
    fn new(p: Participant<'a>, market: u32) -> Self {
        Self {
            portfolio: Portfolio::prepare(p, market).map(Box::new),
            points: Vec::new(),
        }
    }
    fn check(
        &mut self,
        quantity: i128,
        gross: u64,
        fee: u64,
        stress: u16,
        eval: &mut u32,
        hits: &mut u32,
    ) -> Result<()> {
        if let Some(hit) = self
            .points
            .iter()
            .find(|p| p.quantity == quantity && p.gross == gross && p.fee == fee)
        {
            *hits += 1;
            return hit.result;
        }
        *eval += 1;
        let result = self
            .portfolio
            .as_ref()
            .map_err(|e| *e)
            .and_then(|p| p.plan(quantity, gross, fee, stress).map(|_| ()));
        // Bounded memory. Overflow of the memo only costs a re-evaluation.
        if self.points.len() < 32 {
            self.points.push(Point {
                quantity,
                gross,
                fee,
                result,
            });
        }
        result
    }
}

pub struct Evaluator<'a, const N: usize> {
    market: u32,
    stress: u16,
    limits: Limits<N>,
    trader: Participant<'a>,
    makers: [Participant<'a>; N],
    trader_cache: Memo<'a>,
    maker_cache: [Memo<'a>; N],
    pub counts: Counts,
}

impl<'a, const N: usize> Evaluator<'a, N> {
    pub fn new(
        market: u32,
        stress: u16,
        limits: Limits<N>,
        trader: Participant<'a>,
        makers: [Participant<'a>; N],
    ) -> Self {
        Self {
            market,
            stress,
            limits,
            trader,
            makers,
            trader_cache: Memo::new(trader, market),
            maker_cache: makers.map(|p| Memo::new(p, market)),
            counts: Counts::default(),
        }
    }
    /// Only provide pre-quote domains for a complete, consistent prestate. None requests
    /// the full planner path and cannot be interpreted as a rejected allocation.
    pub fn verified_domains(&self) -> Option<[domain::Domain; N]> {
        if !(1..=3).contains(&N) || i128::from(self.stress) > BPS {
            return None;
        }
        let trader = self.trader_cache.portfolio.as_ref().ok()?;
        if !trader.policy_complete {
            return None;
        }
        let mut domains = [None; N];
        for (i, memo) in self.maker_cache.iter().enumerate() {
            let maker = memo.portfolio.as_ref().ok()?;
            if !maker.policy_complete
                || maker.target.2 != trader.target.2
                || maker.p.id == trader.p.id
                || self.makers[..i].iter().any(|m| m.id == maker.p.id)
            {
                return None;
            }
            domains[i] = hard_domain(
                maker.target.1.q,
                maker.p.base_limit,
                self.limits.buy,
                !maker.p.restricted_markets.is_empty(),
                self.limits.quantity,
            );
        }
        Some(domains)
    }

    #[inline(never)]
    pub fn check(&mut self, quotes: [Quote; N]) -> Result<RouteTotals> {
        if i128::from(self.stress) > BPS {
            return Err(Error::Bounds);
        }
        let t = self.limits.check(quotes)?;
        let sign = if self.limits.buy { 1 } else { -1 };
        self.trader_cache.check(
            sign * i128::from(self.limits.quantity),
            t.gross_atoms,
            t.fee_atoms,
            0,
            &mut self.counts.trader_evaluations,
            &mut self.counts.trader_hits,
        )?;
        let snapshot = self
            .trader_cache
            .portfolio
            .as_ref()
            .map_err(|e| *e)?
            .target
            .2;
        for (i, maker) in self.makers.iter().enumerate() {
            if maker.id == self.trader.id || self.makers[..i].iter().any(|m| m.id == maker.id) {
                return Err(Error::Restricted);
            }
            if quotes[i].lots == 0 {
                continue;
            }
            // Match the planner's error precedence even when the snapshot and cash are both bad.
            let idx = maker
                .legs
                .binary_search_by_key(&self.market, |r| r.0)
                .map_err(|_| Error::IncompletePortfolio)?;
            if maker.legs[idx].2 != snapshot {
                return Err(Error::IncompletePortfolio);
            }
            self.maker_cache[i].check(
                -sign * i128::from(quotes[i].lots),
                quotes[i].gross_atoms,
                0,
                self.stress,
                &mut self.counts.maker_evaluations,
                &mut self.counts.maker_hits,
            )?;
        }
        Ok(t)
    }
    /// Only the existing planner can supply a winning state transition.
    pub fn winner(&mut self, quotes: [Quote; N]) -> Result<Fills<N>> {
        self.counts.materializations += 1;
        plan_route(
            self.market,
            self.stress,
            &self.limits,
            quotes,
            self.trader,
            self.makers,
        )
    }
    /// Durable chunks may change the reservation for each gross/fee. Delegate the whole candidate.
    pub fn durable(
        &self,
        chunk: rivalt_v03_core::intents::Chunk,
        quotes: [Quote; N],
    ) -> Result<Fills<N>> {
        let t = self.limits.check(quotes)?;
        let mut p = self.trader;
        p.reserved = chunk.settlement(t.gross_atoms, t.fee_atoms, p.reserved)?.1;
        plan_route(
            self.market,
            self.stress,
            &self.limits,
            quotes,
            p,
            self.makers,
        )
    }
}

#[cfg(kani)]
mod proofs;
