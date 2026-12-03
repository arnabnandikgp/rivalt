//! P06 status-only plans and exact maintenance under the initial zero-recovery policy.
use crate::risk::{funded_units, net_claim, portfolio, portfolio_funded, Health, Snapshot};
use crate::{Error, Position, Result, BPS};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SettlementStatus {
    Normal,
    Pending,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MarketPolicy {
    pub market: u32,
    pub status: SettlementStatus,
    pub epoch: u64,
    pub revision: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DefaultEvidence {
    pub policy: MarketPolicy,
    /// Strictly positive economic deficit in internal quote units at the verified P/F.
    pub deficit: i128,
}

impl MarketPolicy {
    pub fn validate(self) -> Result<Self> {
        if self.revision == 0 || (self.status == SettlementStatus::Pending && self.epoch == 0) {
            return Err(Error::Bounds);
        }
        Ok(self)
    }

    /// The caller must authenticate the isolated account and its market. Neither a pool
    /// shortfall nor a cross leg can supply a deficit to this calculation.
    pub fn observe_isolated(
        self,
        cash: i128,
        position: Position,
        market: Snapshot,
    ) -> Result<DefaultEvidence> {
        self.observe_isolated_funded(funded_units(cash, 0)?, position, market)
    }

    pub fn observe_isolated_funded(
        self,
        units: i128,
        position: Position,
        market: Snapshot,
    ) -> Result<DefaultEvidence> {
        self.validate()?;
        if self.status != SettlementStatus::Normal {
            return Err(Error::Restricted);
        }
        let normal = portfolio_funded(units, 0, &[(self.market, position, market)])?;
        if normal.equity >= 0 {
            return Err(Error::NotInDefault);
        }
        Ok(DefaultEvidence {
            policy: Self {
                market: self.market,
                status: SettlementStatus::Pending,
                epoch: self.epoch.checked_add(1).ok_or(Error::Arithmetic)?,
                revision: self.revision.checked_add(1).ok_or(Error::Arithmetic)?,
            },
            deficit: normal.equity.checked_neg().ok_or(Error::Arithmetic)?,
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PolicyHealth {
    pub normal: Health,
    pub conservative_equity: i128,
    pub conservative_surplus_bps: i128,
    pub restricted: bool,
}

impl PolicyHealth {
    /// Scenario valuation of affected positive claims. The exact result is measured in
    /// quote units times BPS; evaluating a scenario neither impairs claims nor authorizes liquidation.
    pub fn stressed_surplus_bps(self, recovery_bps: u16) -> Result<i128> {
        let recovery = crate::bounded(i128::from(recovery_bps), 0, BPS)?;
        let withheld = self
            .normal
            .equity
            .checked_sub(self.conservative_equity)
            .ok_or(Error::Arithmetic)?;
        self.conservative_surplus_bps
            .checked_add(withheld.checked_mul(recovery).ok_or(Error::Arithmetic)?)
            .ok_or(Error::Arithmetic)
    }
}

/// Supply every occupied market, including flat claims and reservations. The adapter omits
/// genuinely empty slots after checking the full account and validates each policy's current revision.
/// Admission already excludes unpaid positive claims in all markets. The temporary
/// maintenance discount changes neither the financial position nor the normal liquidation test.
pub fn portfolio_policy(
    cash: i128,
    reserved: i128,
    legs: &[(u32, Position, Snapshot)],
    policies: &[MarketPolicy],
) -> Result<PolicyHealth> {
    if legs.len() != policies.len() {
        return Err(Error::IncompletePortfolio);
    }
    let normal = portfolio(cash, reserved, legs)?;
    let mut withheld: i128 = 0;
    let mut restricted = false;
    for (&(id, position, market), &policy) in legs.iter().zip(policies) {
        policy.validate()?;
        if id != policy.market {
            return Err(Error::IncompletePortfolio);
        }
        if policy.status == SettlementStatus::Pending {
            restricted = true;
            withheld = withheld
                .checked_add(net_claim(position, market)?.max(0))
                .ok_or(Error::Arithmetic)?;
        }
    }
    discount(normal, withheld, restricted)
}

pub(crate) fn discount(normal: Health, withheld: i128, restricted: bool) -> Result<PolicyHealth> {
    Ok(PolicyHealth {
        normal,
        conservative_equity: normal
            .equity
            .checked_sub(withheld)
            .ok_or(Error::Arithmetic)?,
        conservative_surplus_bps: normal
            .surplus_bps
            .checked_sub(withheld.checked_mul(BPS).ok_or(Error::Arithmetic)?)
            .ok_or(Error::Arithmetic)?,
        restricted,
    })
}
