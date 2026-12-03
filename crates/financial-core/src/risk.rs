use crate::{bounded, ceil_div, Error, Position, Result, BPS, MAX_CASH, MAX_PRICE, SCALE};

#[derive(Debug, PartialEq, Eq, Clone, Copy)]
pub struct Snapshot {
    pub price: i128,
    pub index: i128,
    pub maintenance_bps: i128,
    pub initial_bps: i128,
}

impl Snapshot {
    pub fn validate(self) -> Result<Self> {
        crate::validate_price(self.price)?;
        bounded(self.index, -MAX_PRICE, MAX_PRICE)?;
        bounded(self.maintenance_bps, 0, BPS - 1)?;
        bounded(self.initial_bps, self.maintenance_bps, BPS)?;
        Ok(self)
    }
}

#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub struct Health {
    pub equity: i128,
    /// Exact maintenance surplus in subatoms multiplied by 10,000.
    pub surplus_bps: i128,
    pub eligible: i128,
    /// The complete portfolio's initial requirement rounded up to funded atoms.
    pub initial_atoms: i128,
}

/// Signed unsettled market value, including open trading and pending funding.
/// Call after validating the full snapshot (in particular its common funding index).
pub(crate) fn net_claim(position: Position, market: Snapshot) -> Result<i128> {
    Ok(
        position.open(market.price)? + position.trading + position.funding + position.checkpoint
            - position.q * market.index,
    )
}

/// Stored whole funded atoms and the same lane's backed remainder in quote units.
pub fn funded_units(atoms: i128, fraction: i128) -> Result<i128> {
    bounded(atoms, 0, MAX_CASH)?;
    bounded(fraction, 0, SCALE - 1)?;
    bounded(atoms * SCALE + fraction, 0, MAX_CASH * SCALE)
}

pub fn portfolio(cash: i128, reserved: i128, legs: &[(u32, Position, Snapshot)]) -> Result<Health> {
    bounded(cash, 0, MAX_CASH)?;
    portfolio_funded(cash * SCALE, reserved, legs)
}

/// Funded cash in internal quote units, with whole-atom reservations and rounded IM.
pub fn portfolio_funded(
    funded_units: i128,
    reserved: i128,
    legs: &[(u32, Position, Snapshot)],
) -> Result<Health> {
    bounded(funded_units, 0, MAX_CASH * SCALE)?;
    bounded(reserved, 0, funded_units / SCALE)?;
    if legs.len() > 16 {
        return Err(Error::Bounds);
    }
    let mut equity = funded_units;
    let mut eligible = funded_units - reserved * SCALE;
    let mut maintenance = 0;
    let mut initial = 0;
    let mut previous = None;
    for &(market, position, snapshot) in legs {
        // Loaders must enumerate every occupied slot, including flat claims.
        if previous.is_some_and(|id| market <= id) {
            return Err(Error::IncompletePortfolio);
        }
        previous = Some(market);
        let m = snapshot.validate()?;
        let claim = net_claim(position, m)?;
        let gross = position.q.abs() * m.price;
        equity += claim;
        eligible += claim.min(0);
        maintenance += gross * m.maintenance_bps;
        initial += gross * m.initial_bps;
    }
    Ok(Health {
        equity,
        surplus_bps: equity * BPS - maintenance,
        eligible,
        initial_atoms: ceil_div(initial, BPS * SCALE)?,
    })
}

#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub struct RiskContribution<const SUBATOM_CASH: bool> {
    pub q: i128,
    pub w: i128,
    pub cash: i128,
}

/// Whole-atom cash payload used by schema-1 and schema-2 risk pages.
pub type Contribution = RiskContribution<false>;
/// Subatom cash payload for risk cells that include an active lane's funded fraction.
pub type FundedContribution = RiskContribution<true>;

impl Contribution {
    pub fn isolated(p: Position, cash: i128) -> Result<Self> {
        p.validate()?;
        bounded(cash, 0, MAX_CASH)?;
        Ok(Self {
            q: p.q,
            w: p.basis - cash * SCALE - p.trading - p.funding - p.checkpoint,
            cash,
        })
    }
}

impl FundedContribution {
    pub fn from_funded(p: Position, funded_units: i128) -> Result<Self> {
        p.validate()?;
        bounded(funded_units, 0, MAX_CASH * SCALE)?;
        Ok(Self {
            q: p.q,
            w: p.basis - funded_units - p.trading - p.funding - p.checkpoint,
            cash: funded_units,
        })
    }
}

impl<const SUBATOM_CASH: bool> RiskContribution<SUBATOM_CASH> {
    pub fn tick(self, width: i128) -> Result<(i128, i128, u8)> {
        if self.q == 0 {
            return Err(Error::Flat);
        }
        bounded(width, 1, MAX_PRICE)?;
        let numerator = self
            .w
            .checked_mul(self.q.signum())
            .ok_or(Error::Arithmetic)?;
        let denominator = self
            .q
            .checked_abs()
            .and_then(|q| q.checked_mul(width))
            .ok_or(Error::Arithmetic)?;
        let tick = numerator.div_euclid(denominator);
        Ok((tick, tick.div_euclid(64), tick.rem_euclid(64) as u8))
    }

    pub fn add_member(self, other: Self) -> Result<Self> {
        if other.q == 0 || (self.q != 0 && self.q.signum() != other.q.signum()) {
            return Err(Error::Bounds);
        }
        let next = Self {
            q: self.q.checked_add(other.q).ok_or(Error::Arithmetic)?,
            w: self.w.checked_add(other.w).ok_or(Error::Arithmetic)?,
            cash: self.cash.checked_add(other.cash).ok_or(Error::Arithmetic)?,
        };
        if cfg!(feature = "fine-index") {
            crate::funding::aggregate_envelope(next.q, next.w)?;
        }
        Ok(next)
    }

    pub fn surplus_bps(self, snapshot: Snapshot) -> Result<i128> {
        let m = snapshot.validate()?;
        if self.q == 0 {
            return Err(Error::Flat);
        }
        let coordinate = (BPS - self.q.signum() * m.maintenance_bps) * m.price - BPS * m.index;
        self.q
            .checked_mul(coordinate)
            .and_then(|x| x.checked_sub(self.w.checked_mul(BPS)?))
            .ok_or(Error::Arithmetic)
    }
}

/// Contribution to exact cross maintenance in subatoms times BPS. The signed
/// virtual cash allocation includes realized claims and never authorizes cash.
pub fn virtual_surplus(p: Position, m: Snapshot, allocation_bps: i128) -> Result<i128> {
    let m = m.validate()?;
    if p.q == 0 {
        return Err(Error::Flat);
    }
    let g = p.open(m.price)? - p.q * m.index + p.checkpoint;
    let mm = p.q.abs() * m.price * m.maintenance_bps;
    allocation_bps
        .checked_add(g * BPS - mm)
        .ok_or(Error::Arithmetic)
}

impl Health {
    /// Additional risk reservations are denominated in whole quote atoms.
    pub fn admits(&self, extra_reserved_atoms: i128) -> Result<bool> {
        bounded(extra_reserved_atoms, 0, MAX_CASH)?;
        let required = self
            .initial_atoms
            .checked_add(extra_reserved_atoms)
            .and_then(|v| v.checked_mul(SCALE))
            .ok_or(Error::Arithmetic)?;
        Ok(self.eligible >= required)
    }
}

/// Coverage of a populated same-side canonical [lower, upper) interval.
/// Equality is liquidatable. A boundary interval requires individual checks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Breach {
    Safe,
    Boundary,
    Full,
}

pub fn classify_interval(
    long: bool,
    lower: i128,
    upper: i128,
    snapshot: Snapshot,
) -> Result<Breach> {
    let m = snapshot.validate()?;
    if lower >= upper {
        return Err(Error::Bounds);
    }
    let shift = if long {
        -m.maintenance_bps
    } else {
        m.maintenance_bps
    };
    let coordinate = (BPS + shift) * m.price - BPS * m.index;
    // Divide X by BPS once to compare with integer endpoints, including negative X.
    // This avoids multiplying a near-limit endpoint by BPS.
    let whole = coordinate.div_euclid(BPS);
    let exact = coordinate.rem_euclid(BPS) == 0;
    if long {
        if whole >= upper {
            Ok(Breach::Safe)
        } else if whole < lower || (whole == lower && exact) {
            Ok(Breach::Full)
        } else {
            Ok(Breach::Boundary)
        }
    } else if whole < lower {
        Ok(Breach::Safe)
    } else if whole >= upper {
        Ok(Breach::Full)
    } else {
        Ok(Breach::Boundary)
    }
}

pub fn fully_breached(long: bool, lower: i128, upper: i128, snapshot: Snapshot) -> Result<bool> {
    Ok(classify_interval(long, lower, upper, snapshot)? == Breach::Full)
}

/// Conservative upper bounds (positive residual, deficit) in subatoms.
pub fn receipt_bounds(q: i128, lower: i128, upper: i128, y: i128) -> Result<(i128, i128)> {
    if lower >= upper || q == 0 {
        return Err(Error::Bounds);
    }
    let at = |k| {
        y.checked_sub(k)
            .and_then(|d| q.checked_mul(d))
            .ok_or(Error::Arithmetic)
    };
    let a = at(lower)?;
    let b = at(upper)?;
    Ok((
        a.max(b).max(0),
        a.min(b).min(0).checked_neg().ok_or(Error::Arithmetic)?,
    ))
}
