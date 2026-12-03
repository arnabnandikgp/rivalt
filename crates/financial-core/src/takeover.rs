//! Individual isolated takeover valuation at one authenticated price and funding index.
//! A quote is not a completed liquidation. The adapter must fund the residual or cover
//! the deficit, transfer the lot, reindex both accounts and commit all postings together.
use crate::default::{MarketPolicy, SettlementStatus};
use crate::resolution::InsuranceBalances;
use crate::risk::{net_claim, portfolio_funded, Snapshot};
use crate::settlement::ClaimsDelta;
use crate::{bounded, Error, Position, Result, MAX_CASH, MAX_LOTS, SCALE};

#[derive(Clone, Copy, Debug)]
pub struct Receiver {
    pub position: Position,
    /// Exclusive cash already committed to this isolated receiver in whole atoms.
    pub committed_cash: i128,
    pub reserved_cash: i128,
    pub max_base: i128,
    pub reserved_base: i128,
    pub stress_atoms: i128,
}

impl Receiver {
    /// Only the receiver's own committed collateral and capacity can fund the newly assigned base.
    pub fn accept(
        self,
        market: u32,
        snapshot: Snapshot,
        quantity: i128,
        receiver_fraction: i128,
    ) -> Result<Position> {
        snapshot.validate()?;
        bounded(self.committed_cash, 0, MAX_CASH)?;
        bounded(receiver_fraction, 0, SCALE - 1)?;
        bounded(self.max_base, 1, MAX_LOTS)?;
        bounded(self.reserved_base, 0, self.max_base)?;
        bounded(self.stress_atoms, 0, MAX_CASH)?;
        let taken = self
            .position
            .fill(quantity, snapshot.price, snapshot.index)?;
        if taken.q.abs() > self.max_base - self.reserved_base {
            return Err(Error::Bounds);
        }
        let post = portfolio_funded(
            self.committed_cash * SCALE + receiver_fraction,
            self.reserved_cash,
            &[(market, taken, snapshot)],
        )?;
        if post.eligible < (post.initial_atoms + self.stress_atoms) * SCALE {
            return Err(Error::Minimum);
        }

        // Closing against existing inventory may realize a gain or loss at the transfer mark.
        if net_claim(taken, snapshot)? != net_claim(self.position, snapshot)? {
            return Err(Error::Arithmetic);
        }
        Ok(taken)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TakeoverValue {
    market: u32,
    trader_funded_units: i128,
    pub transferred: i128,
    pub receiver_after: Position,
    /// All remaining trading and funding obligations after the marked close, before settlement.
    trader_closed: Position,
    pub equity: i128,
    pub maintenance_surplus_bps: i128,
}

pub fn value(
    market: u32,
    snapshot: Snapshot,
    trader: Position,
    cash: i128,
    reserved: i128,
    receiver: Receiver,
) -> Result<TakeoverValue> {
    bounded(cash, 0, MAX_CASH)?;
    value_funded(
        market,
        snapshot,
        trader,
        cash * SCALE,
        reserved,
        receiver,
        0,
    )
}

/// The distressed lane and receiver each supply only their own funded balance.
/// A trader's separate fractional entitlement is never part of position admission.
pub fn value_funded(
    market: u32,
    snapshot: Snapshot,
    trader: Position,
    trader_funded_units: i128,
    reserved: i128,
    receiver: Receiver,
    receiver_fraction: i128,
) -> Result<TakeoverValue> {
    let health = portfolio_funded(trader_funded_units, reserved, &[(market, trader, snapshot)])?;
    if reserved != 0 || trader.q == 0 || health.surplus_bps > 0 {
        return Err(Error::Restricted);
    }
    let taken = receiver.accept(market, snapshot, trader.q, receiver_fraction)?;
    let closed = trader
        .fill(-trader.q, snapshot.price, snapshot.index)?
        .net_realized();
    if closed.trading + closed.funding != health.equity - trader_funded_units {
        return Err(Error::Arithmetic);
    }
    Ok(TakeoverValue {
        market,
        trader_funded_units,
        transferred: trader.q,
        receiver_after: taken,
        trader_closed: closed,
        equity: health.equity,
        maintenance_surplus_bps: health.surplus_bps,
    })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TraderResidual {
    pub credit_atoms: i128,
    pub retained_units: i128,
}

/// Allocate newly funded equity to the same trader in the same collateral domain.
/// The caller authenticates ownership and proves that the whole exact amount is backed.
pub fn credit_residual(previous_units: i128, funded_units: i128) -> Result<TraderResidual> {
    bounded(previous_units, 0, SCALE - 1)?;
    bounded(funded_units, 0, MAX_CASH * SCALE)?;
    let accumulated = previous_units + funded_units;
    Ok(TraderResidual {
        credit_atoms: accumulated / SCALE,
        retained_units: accumulated % SCALE,
    })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ClosureAllocation {
    pub trader_flat: Position,
    pub pool_units: i128,
    pub trader_residual: TraderResidual,
    /// A nonzero value requires a funded insurance draw before committing this transfer.
    pub required_insurance_units: i128,
    /// Tags the same flat position already included in signed claims.
    pub frozen_claim_epoch: Option<u64>,
    pub journal: ClaimsDelta,
}

/// Distinct postings for a fully covered same-transaction transfer. A funded
/// market draw and an extinguished trader debt have separate external journal entries.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InsuredTakeover {
    pub closure: ClosureAllocation,
    pub drawn: InsuranceBalances,
    pub settled: InsuranceBalances,
    pub draw_journal: ClaimsDelta,
    pub refund_journal: ClaimsDelta,
    pub writeoff_journal: ClaimsDelta,
}

impl TakeoverValue {
    pub fn trader_closed(&self) -> Position {
        self.trader_closed
    }

    /// Use the actual authenticated economic shortfall. The adapter must bind the
    /// canonical source and closure identity, make both token movements, and commit
    /// the positions and custody postings together. This does not enter a default epoch.
    pub fn insure(
        self,
        policy: MarketPolicy,
        source: InsuranceBalances,
        owner_carry: i128,
        funding_epoch: u64,
    ) -> Result<InsuredTakeover> {
        if source.market != self.market || self.equity >= 0 {
            return Err(Error::Restricted);
        }
        let mut closure = self.allocate(policy, source.available_units, owner_carry)?;
        let face = closure.required_insurance_units;
        if face != -self.equity
            || closure.trader_flat.q != 0
            || closure.trader_flat.trading + closure.trader_flat.funding != -face
        {
            return Err(Error::Arithmetic);
        }
        let collected = InsuranceBalances {
            available_units: closure.pool_units,
            ..source
        };
        let (atoms, drawn, draw_journal) = collected.reserve(face, funding_epoch)?;
        let (settled, refund_journal) = drawn.release_reservation(atoms * SCALE, face)?;
        let writeoff_journal = ClaimsDelta::checked(face, 0, -face)?;
        closure.trader_flat = Position::default();
        closure.required_insurance_units = 0;
        closure.pool_units = settled.available_units;
        Ok(InsuredTakeover {
            closure,
            drawn,
            settled,
            draw_journal,
            refund_journal,
            writeoff_journal,
        })
    }
    /// Allocate only the trader's existing cash and this market's unreserved resources.
    /// Debts after collection remain explicit until an independently funded insurance transition.
    pub fn allocate(
        self,
        policy: MarketPolicy,
        pool_units: i128,
        owner_carry: i128,
    ) -> Result<ClosureAllocation> {
        policy.validate()?;
        if policy.market != self.market {
            return Err(Error::Restricted);
        }
        bounded(pool_units, 0, MAX_CASH * SCALE)?;
        let closed = self.trader_closed;
        let claim = closed.trading + closed.funding;
        let frozen = policy.status == SettlementStatus::Pending && claim > 0;
        let pay = if frozen { 0 } else { claim.max(0) };
        if pay > pool_units {
            return Err(Error::Minimum);
        }
        let available = self.trader_funded_units;
        let collect = available.min((-claim).max(0));
        let exact_residual = available - collect + pay;
        let trader_residual = credit_residual(owner_carry, exact_residual)?;
        let next_pool = bounded(pool_units + collect - pay, 0, MAX_CASH * SCALE)?;
        // The marked close has netted opposite categories. Preserve any unpaid category.
        let mut flat = closed;
        let settled = collect - pay;
        let trading_change = settled.abs().min(closed.trading.abs()) * settled.signum();
        flat.trading += trading_change;
        flat.funding += settled - trading_change;
        let flat = flat.validate()?;
        let outstanding = flat.trading + flat.funding;
        let journal = ClaimsDelta::checked(outstanding - claim, next_pool - pool_units, 0)?;
        Ok(ClosureAllocation {
            trader_flat: flat,
            pool_units: next_pool,
            trader_residual,
            required_insurance_units: (-outstanding).max(0),
            frozen_claim_epoch: frozen.then_some(policy.epoch),
            journal,
        })
    }
}

/// None means the owner has not requested release. All times use the market's
/// configured clock. An existing position or reservation still survives expiry.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ExitNotice {
    effective_at: Option<i64>,
}

impl ExitNotice {
    pub fn from_deadline(effective_at: Option<i64>) -> Result<Self> {
        if effective_at.is_some_and(|end| end <= 0) {
            return Err(Error::Bounds);
        }
        Ok(Self { effective_at })
    }

    pub fn effective_at(self) -> Option<i64> {
        self.effective_at
    }

    pub fn request(self, now: i64, cooldown: i64) -> Result<Self> {
        if self.effective_at.is_some() || now < 0 || cooldown <= 0 {
            return Err(Error::Restricted);
        }
        Ok(Self {
            effective_at: Some(now.checked_add(cooldown).ok_or(Error::Arithmetic)?),
        })
    }

    pub fn accepts_new_takeover(self, now: i64) -> bool {
        now >= 0 && self.effective_at.is_none_or(|end| now < end)
    }

    pub fn can_release(
        self,
        now: i64,
        position: Position,
        reserved_base: i128,
        reserved_cash: i128,
    ) -> Result<bool> {
        let flat = position.validate()? == Position::default();
        bounded(reserved_base, 0, MAX_LOTS)?;
        bounded(reserved_cash, 0, MAX_CASH)?;
        Ok(self.effective_at.is_some_and(|end| now >= end)
            && flat
            && reserved_base == 0
            && reserved_cash == 0)
    }
}
