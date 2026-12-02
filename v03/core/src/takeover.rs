//! Individual isolated takeover valuation at one authenticated price and funding index.
//! A quote is not a completed liquidation. The adapter must fund the residual or cover
//! the deficit, transfer the lot, reindex both accounts and commit all postings together.
use crate::default::{MarketPolicy, SettlementStatus};
use crate::risk::{net_claim, portfolio, Snapshot};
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

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TakeoverValue {
    market: u32,
    trader_cash: i128,
    pub transferred: i128,
    pub receiver_after: Position,
    /// All remaining trading and funding obligations after the marked close, before settlement.
    pub trader_closed: Position,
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
    let health = portfolio(cash, reserved, &[(market, trader, snapshot)])?;
    if reserved != 0 || trader.q == 0 || health.surplus_bps > 0 {
        return Err(Error::Restricted);
    }
    bounded(receiver.max_base, 1, MAX_LOTS)?;
    bounded(receiver.reserved_base, 0, receiver.max_base)?;
    bounded(receiver.stress_atoms, 0, MAX_CASH)?;
    let taken = receiver
        .position
        .fill(trader.q, snapshot.price, snapshot.index)?;
    if taken.q.abs() > receiver.max_base - receiver.reserved_base {
        return Err(Error::Bounds);
    }
    let post = portfolio(
        receiver.committed_cash,
        receiver.reserved_cash,
        &[(market, taken, snapshot)],
    )?;
    if post.eligible < (post.initial_atoms + receiver.stress_atoms) * SCALE {
        return Err(Error::Minimum);
    }
    let closed = trader
        .fill(-trader.q, snapshot.price, snapshot.index)?
        .net_realized();
    // Netting against the receiver's inventory can realize PnL. Its signed economic
    // claim at the common mark must remain the same, regardless of its new cost basis.
    if net_claim(taken, snapshot)? != net_claim(receiver.position, snapshot)?
        || closed.trading + closed.funding != health.equity - cash * SCALE
    {
        return Err(Error::Arithmetic);
    }
    Ok(TakeoverValue {
        market,
        trader_cash: cash,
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

impl TakeoverValue {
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
        let available = self.trader_cash * SCALE;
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
