//! Funding index ticks are one millionth of a quote accounting subatom per lot.
//! Price inputs remain in the maker/oracle accounting unit. Index and claim
//! products retain the finer denomination through settlement and risk adapters.
use crate::{bounded, Error, Result, BPS, MAX_LOTS, MAX_ORACLE_PRICE as MAX_PRICE};

pub const INDEX_TICKS_PER_SUBATOM: i128 = 1_000_000;
pub const RATE_SCALE: i128 = 10_i128.pow(21);
pub const MAX_INDEX: i128 = MAX_PRICE * INDEX_TICKS_PER_SUBATOM;
const SECONDS_PER_HOUR: i128 = 3_600;

/// Minimum number of whole executable lots that covers the configured quote-atom target.
pub fn impact_lots(target_atoms: u64, oracle: i128) -> Result<u64> {
    let target = bounded(i128::from(target_atoms), 1, crate::MAX_CASH)?;
    bounded(oracle, 1, MAX_PRICE)?;
    let lots = crate::ceil_div(target * crate::PRICE_SUBATOMS_PER_ATOM, oracle)?;
    Ok(bounded(lots, 1, MAX_LOTS)? as u64)
}

pub struct ReportedDepth {
    pub lots: u64,
    pub bid_depth: u64,
    pub ask_depth: u64,
    pub bid_gross_atoms: u64,
    pub ask_gross_atoms: u64,
}

impl ReportedDepth {
    pub fn premium(
        self,
        target_atoms: u64,
        oracle: i128,
        max_deviation_bps: u16,
    ) -> Result<Premium> {
        let required = impact_lots(target_atoms, oracle)?;
        let depth = required..=(2 * MAX_LOTS) as u64;
        if self.lots != required
            || !depth.contains(&self.ask_depth)
            || !depth.contains(&self.bid_depth)
        {
            return Err(Error::Bounds);
        }
        impact_from_gross(
            oracle,
            i128::from(required),
            i128::from(self.bid_gross_atoms) * crate::PRICE_SUBATOMS_PER_ATOM,
            i128::from(self.ask_gross_atoms) * crate::PRICE_SUBATOMS_PER_ATOM,
            max_deviation_bps,
        )
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Premium {
    pub rate: i128,
    /// Exact signed discarded fraction of one rate unit is remainder / denominator.
    pub remainder: i128,
    pub denominator: i128,
}

pub fn impact_premium(
    oracle: i128,
    bid: i128,
    ask: i128,
    max_deviation_bps: u16,
) -> Result<Premium> {
    impact_from_gross(oracle, 1, bid, ask, max_deviation_bps)
}

/// Use the exact notionals of both reported routes to avoid first rounding a VWAP.
/// All three price/notional arguments use accounting subatoms.
pub fn impact_from_gross(
    oracle: i128,
    lots: i128,
    bid_gross: i128,
    ask_gross: i128,
    max_deviation_bps: u16,
) -> Result<Premium> {
    bounded(oracle, 1, MAX_PRICE)?;
    bounded(lots, 1, MAX_LOTS)?;
    bounded(bid_gross, lots, MAX_PRICE * lots)?;
    bounded(ask_gross, bid_gross, MAX_PRICE * lots)?;
    let reference = oracle * lots;
    let limit = bounded(i128::from(max_deviation_bps), 0, BPS)? * reference;
    if (bid_gross - reference).abs() * BPS > limit || (ask_gross - reference).abs() * BPS > limit {
        return Err(Error::Bounds);
    }
    let distance = (bid_gross - reference).max(0) - (reference - ask_gross).max(0);
    let (whole, rem) = product_div(
        RATE_SCALE as u128,
        distance.unsigned_abs(),
        reference as u128,
    );
    Ok(Premium {
        rate: distance.signum() * whole as i128,
        remainder: distance.signum() * rem as i128,
        denominator: reference,
    })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Accumulation {
    pub weighted_rate: i128,
    pub covered_seconds: u32,
}

impl Accumulation {
    /// Integrate only the preceding observation. Epoch bounds, monotonicity,
    /// and the report's authenticated acceptance time belong to the caller.
    pub fn segment(self, rate: i128, elapsed: u32, hold: u32, epoch_seconds: u32) -> Result<Self> {
        bounded(rate, -RATE_SCALE, RATE_SCALE)?;
        bounded(i128::from(epoch_seconds), 1, SECONDS_PER_HOUR)?;
        bounded(i128::from(hold), 1, i128::from(epoch_seconds))?;
        if self.covered_seconds > epoch_seconds
            || self.weighted_rate.unsigned_abs()
                > RATE_SCALE as u128 * u128::from(self.covered_seconds)
        {
            return Err(Error::Bounds);
        }
        let seconds = elapsed.min(hold);
        let covered = self
            .covered_seconds
            .checked_add(seconds)
            .filter(|v| *v <= epoch_seconds)
            .ok_or(Error::Bounds)?;
        Ok(Self {
            weighted_rate: self.weighted_rate + rate * i128::from(seconds),
            covered_seconds: covered,
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Increment {
    pub ticks: i128,
    /// Signed remainder / denominator of one index tick, local to this epoch.
    pub remainder: i128,
    pub denominator: i128,
}

/// Given n <= d and a <= 10^21, return the quotient and remainder of a*n/d.
/// The fallback processes bits of a. Prefix quotient never exceeds a. The
/// remainder intermediate is below 3*d <= 3.2e29, including maximal coverage.
fn product_div(a: u128, n: u128, d: u128) -> (u128, u128) {
    if let Some(product) = a.checked_mul(n) {
        return (product / d, product % d);
    }
    let mut quotient = 0;
    let mut remainder = 0;
    for bit in (0..(128 - a.leading_zeros())).rev() {
        let extended = 2 * remainder + ((a >> bit) & 1) * n;
        quotient = 2 * quotient + extended / d;
        remainder = extended % d;
    }
    (quotient, remainder)
}

pub fn epoch_increment(
    boundary_price: i128,
    samples: Accumulation,
    seconds: u32,
    hourly_cap_bps: u16,
) -> Result<Increment> {
    bounded(boundary_price, 1, MAX_PRICE)?;
    let duration = bounded(i128::from(seconds), 1, SECONDS_PER_HOUR)?;
    let covered = bounded(i128::from(samples.covered_seconds), 1, duration)?;
    let cap = bounded(i128::from(hourly_cap_bps), 0, BPS)?;
    let integral = bounded(
        samples.weighted_rate,
        -covered * RATE_SCALE,
        covered * RATE_SCALE,
    )?;
    if 5 * covered < 4 * duration {
        return Err(Error::Minimum);
    }
    let hourly_den = 8 * covered * RATE_SCALE;
    let (num, den) = if integral.abs() * BPS > cap * hourly_den {
        (cap, BPS)
    } else {
        (integral.abs(), hourly_den)
    };
    let denominator = den * SECONDS_PER_HOUR;
    let (whole, rem) = product_div(
        (boundary_price * INDEX_TICKS_PER_SUBATOM) as u128,
        (num * duration) as u128,
        denominator as u128,
    );
    let sign = integral.signum();
    Ok(Increment {
        ticks: sign * whole as i128,
        remainder: sign * rem as i128,
        denominator,
    })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Index {
    pub epoch: u64,
    pub ticks: i128,
}

impl Index {
    pub fn advance(self, expected: u64, increment: Increment) -> Result<Self> {
        if expected != self.epoch {
            return Err(Error::Bounds);
        }
        bounded(self.ticks, -MAX_INDEX, MAX_INDEX)?;
        bounded(increment.ticks, -MAX_INDEX, MAX_INDEX)?;
        Ok(Self {
            epoch: self.epoch.checked_add(1).ok_or(Error::Arithmetic)?,
            ticks: bounded(self.ticks + increment.ticks, -MAX_INDEX, MAX_INDEX)?,
        })
    }
}

/// Signed funding claim of a boundary holder, in fine ticks of quote value.
/// The checkpoint is the signed product of its size and its last common index.
pub fn accrued(lots: i128, checkpoint: i128, index: i128) -> Result<i128> {
    bounded(lots, -MAX_LOTS, MAX_LOTS)?;
    bounded(index, -MAX_INDEX, MAX_INDEX)?;
    let maximum = lots.abs() * MAX_INDEX;
    bounded(checkpoint, -maximum, maximum)?;
    if lots != 0 && checkpoint % lots != 0 {
        return Err(Error::Bounds);
    }
    Ok(checkpoint - lots * index)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Schedule {
    pub seconds: u32,
    pub max_hold: u32,
    pub grace: u32,
    pub boundary_age: u32,
    pub cap_bps: u16,
}
impl Schedule {
    pub fn validate(self) -> Result<Self> {
        bounded(i128::from(self.seconds), 1, SECONDS_PER_HOUR)?;
        bounded(i128::from(self.max_hold), 1, i128::from(self.seconds))?;
        bounded(i128::from(self.grace), 1, i128::from(self.seconds))?;
        bounded(i128::from(self.boundary_age), 1, SECONDS_PER_HOUR)?;
        bounded(i128::from(self.cap_bps), 0, BPS)?;
        Ok(self)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BoundaryMark {
    pub price: i128,
    pub published_at: i64,
    pub accepted_at: i64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Observation {
    pub accepted_at: i64,
    pub rate: i128,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Epoch {
    pub start: i64,
    pub index: Index,
    pub sequence: u64,
    pub last: Option<Observation>,
    pub observed: Accumulation,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    Covered,
    InsufficientCoverage,
    MissingBoundary,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Finalized {
    pub next: Epoch,
    pub increment: Increment,
    pub observed: Accumulation,
    pub outcome: Outcome,
}

impl Epoch {
    pub fn empty(start: i64, index: Index) -> Result<Self> {
        if start < 0 {
            return Err(Error::Bounds);
        }
        bounded(index.ticks, -MAX_INDEX, MAX_INDEX)?;
        Ok(Self {
            start,
            index,
            sequence: 0,
            last: None,
            observed: Accumulation {
                weighted_rate: 0,
                covered_seconds: 0,
            },
        })
    }

    fn end(self, cfg: Schedule) -> Result<i64> {
        cfg.validate()?;
        self.start
            .checked_add(i64::from(cfg.seconds))
            .ok_or(Error::Arithmetic)
    }

    fn through(self, at: i64, cfg: Schedule) -> Result<Accumulation> {
        match self.last {
            Some(report) => {
                if report.accepted_at < self.start {
                    return Err(Error::Bounds);
                }
                let elapsed = at
                    .checked_sub(report.accepted_at)
                    .and_then(|n| u32::try_from(n).ok())
                    .ok_or(Error::Bounds)?;
                self.observed
                    .segment(report.rate, elapsed, cfg.max_hold, cfg.seconds)
            }
            None if self.observed.covered_seconds == 0 && self.observed.weighted_rate == 0 => {
                Ok(self.observed)
            }
            None => Err(Error::Bounds),
        }
    }

    pub fn sample(
        mut self,
        cfg: Schedule,
        epoch: u64,
        expected_seq: u64,
        at: i64,
        premium: Premium,
    ) -> Result<Self> {
        let end = self.end(cfg)?;
        if epoch != self.index.epoch
            || expected_seq != self.sequence
            || at < self.start
            || at >= end
            || self.last.is_some_and(|p| at <= p.accepted_at)
        {
            return Err(Error::Bounds);
        }
        bounded(premium.rate, -RATE_SCALE, RATE_SCALE)?;
        self.observed = self.through(at, cfg)?;
        self.last = Some(Observation {
            accepted_at: at,
            rate: premium.rate,
        });
        self.sequence = self.sequence.checked_add(1).ok_or(Error::Arithmetic)?;
        Ok(self)
    }

    pub fn finalize(
        self,
        cfg: Schedule,
        epoch: u64,
        now: i64,
        boundary: Option<BoundaryMark>,
    ) -> Result<Finalized> {
        let end = self.end(cfg)?;
        if epoch != self.index.epoch || now < end {
            return Err(Error::Bounds);
        }
        let observed = self.through(end, cfg)?;
        let mark = boundary.filter(|p| {
            p.published_at >= 0
                && p.published_at <= p.accepted_at
                && p.accepted_at <= end
                && end - p.published_at <= i64::from(cfg.boundary_age)
        });
        let outcome = if 5 * u64::from(observed.covered_seconds) < 4 * u64::from(cfg.seconds) {
            Outcome::InsufficientCoverage
        } else if mark.is_none() {
            Outcome::MissingBoundary
        } else {
            Outcome::Covered
        };
        let increment = match (outcome, mark) {
            (Outcome::Covered, Some(p)) => {
                epoch_increment(p.price, observed, cfg.seconds, cfg.cap_bps)?
            }
            _ => {
                if now
                    < end
                        .checked_add(i64::from(cfg.grace))
                        .ok_or(Error::Arithmetic)?
                {
                    return Err(Error::Minimum);
                }
                Increment {
                    ticks: 0,
                    remainder: 0,
                    denominator: 1,
                }
            }
        };
        let next = Self::empty(end, self.index.advance(epoch, increment)?)?;
        Ok(Finalized {
            next,
            increment,
            observed,
            outcome,
        })
    }
}

/// Bounds for valuing 16 positions in a common fine quote denomination.
/// Trading/realized funding each have the original economic coefficient limit.
/// One leg's open and pending components each fit twice size × price/index.
pub const MAX_CLAIM_TICKS: i128 = crate::COEFFICIENT_LIMIT_SUBATOMS * INDEX_TICKS_PER_SUBATOM;
pub const TICKS_PER_ATOM: i128 = crate::PRICE_SUBATOMS_PER_ATOM * INDEX_TICKS_PER_SUBATOM;
const MAX_LEG_CLAIM: i128 = 2 * MAX_CLAIM_TICKS + 4 * MAX_LOTS * MAX_INDEX;
const MAX_PORTFOLIO_EQUITY: i128 = crate::MAX_CASH * TICKS_PER_ATOM + 16 * MAX_LEG_CLAIM;
const _: () = {
    assert!(MAX_PORTFOLIO_EQUITY < i128::MAX / BPS - 16 * MAX_LOTS * MAX_INDEX);
    assert!(MAX_PRICE < i128::MAX / RATE_SCALE);
    assert!(MAX_LOTS * MAX_INDEX < i128::MAX / 2);
};

/// Admit a compressed same-side Q/W only when health remains representable at
/// every supported mark, funding index and maintenance rate. A direct check of
/// today's surplus would allow aggregates that fail to revalue after a shock.
pub fn aggregate_envelope(lots: i128, weighted_key_ticks: i128) -> Result<()> {
    let q = lots.unsigned_abs();
    let w = weighted_key_ticks.unsigned_abs();
    let worst = q
        .checked_mul((3 * BPS * MAX_INDEX) as u128)
        .and_then(|n| n.checked_add(w.checked_mul(BPS as u128)?))
        .ok_or(Error::Arithmetic)?;
    if worst > i128::MAX as u128 {
        return Err(Error::Arithmetic);
    }
    Ok(())
}
