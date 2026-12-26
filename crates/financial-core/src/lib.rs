//! Pure P01 transitions. All returned plans are values; rejected calculations
//! cannot mutate a caller's previous state. No program entrypoints or custody.
pub mod adl;
#[cfg(feature = "unified")]
pub mod admission;
#[cfg(feature = "unified")]
pub mod capacity;
pub mod cohort;
pub mod cross_liquidation;
pub mod default;
pub mod funding;
pub mod intents;
pub mod obligations;
pub mod receipt;
pub mod resolution;
pub mod risk;
pub mod routing;
pub mod settlement;
pub mod takeover;
pub mod withdrawal;

/// External price/route resolution, independent of the financial account version.
pub const PRICE_SUBATOMS_PER_ATOM: i128 = 1_000_000;
pub const MAX_ORACLE_PRICE: i128 = 1_000_000_000_000_000;
pub const COEFFICIENT_LIMIT_SUBATOMS: i128 = 10_i128.pow(26);
/// Common internal quote units per external price subatom, fixed at build time.
#[cfg(feature = "fine-index")]
pub const PRICE_QUANTUM: i128 = funding::INDEX_TICKS_PER_SUBATOM;
#[cfg(not(feature = "fine-index"))]
pub const PRICE_QUANTUM: i128 = 1;
pub const SCALE: i128 = PRICE_SUBATOMS_PER_ATOM * PRICE_QUANTUM;
pub const BPS: i128 = 10_000;
pub const MAX_LOTS: i128 = 100_000_000;
pub const MAX_PRICE: i128 = MAX_ORACLE_PRICE * PRICE_QUANTUM;
pub const MAX_CASH: i128 = 1_000_000_000_000_000;
pub const MAX_COEFFICIENT: i128 = COEFFICIENT_LIMIT_SUBATOMS * PRICE_QUANTUM;

#[derive(Debug, PartialEq, Eq, Clone, Copy)]
pub enum Error {
    Bounds,
    Arithmetic,
    Flat,
    Debt,
    Minimum,
    Restricted,
    IncompletePortfolio,
    NotInDefault,
    InsuranceCapacity,
    ReceiverCapacity,
}

pub type Result<T> = core::result::Result<T, Error>;

pub(crate) fn bounded(n: i128, low: i128, high: i128) -> Result<i128> {
    if (low..=high).contains(&n) {
        Ok(n)
    } else {
        Err(Error::Bounds)
    }
}

pub(crate) fn validate_price(value: i128) -> Result<()> {
    bounded(value, PRICE_QUANTUM, MAX_PRICE)?;
    if value % PRICE_QUANTUM != 0 {
        return Err(Error::Bounds);
    }
    Ok(())
}

pub(crate) fn ceil_div(n: i128, positive: i128) -> Result<i128> {
    if positive <= 0 {
        return Err(Error::Bounds);
    }
    // Avoid negating i128::MIN and avoid overflowing n + denominator - 1.
    let whole = n.div_euclid(positive);
    Ok(whole + i128::from(n.rem_euclid(positive) != 0))
}

#[derive(Debug, Default, PartialEq, Eq, Clone, Copy)]
pub struct Position {
    pub q: i128,
    pub basis: i128,
    pub checkpoint: i128,
    pub trading: i128,
    pub funding: i128,
}

impl Position {
    pub fn validate(self) -> Result<Self> {
        bounded(self.q, -MAX_LOTS, MAX_LOTS)?;
        for coefficient in [self.basis, self.checkpoint, self.trading, self.funding] {
            bounded(coefficient, -MAX_COEFFICIENT, MAX_COEFFICIENT)?;
        }
        if self.q == 0 && (self.basis != 0 || self.checkpoint != 0) {
            return Err(Error::Bounds);
        }
        if self.q != 0 {
            let magnitude = self.q.abs();
            // Entry is a combination of strictly positive bounded prices.
            // J is an exact product of q and the last common checkpoint.
            bounded(
                self.basis * self.q.signum(),
                magnitude * PRICE_QUANTUM,
                magnitude * MAX_PRICE,
            )?;
            if self.basis % PRICE_QUANTUM != 0 {
                return Err(Error::Bounds);
            }
            if self.checkpoint % self.q != 0 || self.checkpoint.abs() > magnitude * MAX_PRICE {
                return Err(Error::Bounds);
            }
        }
        Ok(self)
    }

    pub fn open(self, price: i128) -> Result<i128> {
        self.validate()?;
        validate_price(price)?;
        Ok(self.q * price - self.basis)
    }

    pub fn realize_funding(mut self, index: i128) -> Result<Self> {
        self.validate()?;
        bounded(index, -MAX_PRICE, MAX_PRICE)?;
        let new_checkpoint = self.q * index;
        self.funding += self.checkpoint - new_checkpoint;
        self.checkpoint = new_checkpoint;
        self.validate()
    }

    pub fn fill(self, delta: i128, price: i128, index: i128) -> Result<Self> {
        validate_price(price)?;
        bounded(delta, -2 * MAX_LOTS, 2 * MAX_LOTS)?;
        self.fill_notional(delta, delta.abs() * price, index)
    }

    /// One financial fill at exact gross subatoms. Aggregate all taker executions
    /// before splitting closed and reopened quantity. Each maker supplies its own gross.
    pub fn fill_notional(self, delta: i128, gross: i128, index: i128) -> Result<Self> {
        bounded(delta, -2 * MAX_LOTS, 2 * MAX_LOTS)?;
        let size = delta.abs();
        if size == 0 {
            return Err(Error::Bounds);
        }
        bounded(gross, size * PRICE_QUANTUM, size * MAX_PRICE)?;
        if gross % PRICE_QUANTUM != 0 {
            return Err(Error::Bounds);
        }
        let signed = delta.signum() * gross;
        let mut next = self.realize_funding(index)?;
        let new_q = bounded(self.q + delta, -MAX_LOTS, MAX_LOTS)?;
        if self.q != 0 && delta.signum() != self.q.signum() {
            let closed = self.q.abs().min(size);
            // On partial close the whole incoming gross is integral. On reversal
            // the entire old basis is integral. Only one of these terms can be fractional.
            let closed_execution =
                (-signed * closed).div_euclid(size * PRICE_QUANTUM) * PRICE_QUANTUM;
            let cost = ceil_div(self.basis * closed, self.q.abs() * PRICE_QUANTUM)? * PRICE_QUANTUM;
            let realized = closed_execution - cost;
            next.trading += realized;
            next.basis += signed + realized;
        } else {
            next.basis += signed;
        }
        next.q = new_q;
        next.checkpoint = new_q * index;
        next.validate()
    }

    pub fn realize_loss(mut self, price: i128) -> Result<Self> {
        let loss = self.open(price)?.min(0);
        self.trading += loss;
        self.basis += loss;
        self.validate()
    }

    pub fn prepare(self, price: i128, index: i128) -> Result<Self> {
        Ok(self
            .realize_funding(index)?
            .realize_loss(price)?
            .net_realized())
    }

    pub(crate) fn net_realized(mut self) -> Self {
        let p = &mut self;
        if p.trading.signum() != p.funding.signum() {
            let offset = p.trading.signum() * p.trading.abs().min(p.funding.abs());
            p.trading -= offset;
            p.funding += offset;
        }
        self
    }
}

/// The P03 adapter admits the entire post-route state before committing either side.
/// This pair primitive verifies exposure and signed claims at one common snapshot.
pub fn matched_fill(
    left: Position,
    right: Position,
    delta: i128,
    price: i128,
    index: i128,
) -> Result<(Position, Position)> {
    let a = left.fill(delta, price, index)?;
    let b = right.fill(-delta, price, index)?;
    let claim =
        |p: Position| p.trading + p.funding + p.q * (price - index) - p.basis + p.checkpoint;
    if a.q + b.q != left.q + right.q || claim(a) + claim(b) != claim(left) + claim(right) {
        return Err(Error::Arithmetic);
    }
    Ok((a, b))
}

#[cfg(kani)]
mod proofs;
