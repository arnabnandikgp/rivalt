//! Bounded P06 arithmetic for a single verified default or reservation.
//! These plans do not authenticate accounts, qualify a takeover or authorize a haircut.
use crate::default::{DefaultEvidence, SettlementStatus};
use crate::settlement::ClaimsDelta;
use crate::{bounded, ceil_div, Error, Position, Result, MAX_CASH, SCALE};

/// The adapter binds the canonical obligation address and incarnation to the verified epoch.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CaseId {
    pub market: u32,
    pub custody_shard: u16,
    pub epoch: u64,
    pub obligation: [u8; 32],
    pub generation: u64,
}

#[derive(Debug, PartialEq, Eq)]
pub struct WrittenOffDebt {
    id: CaseId,
    face_units: i128,
    uncovered_units: i128,
}

impl WrittenOffDebt {
    pub fn uncovered_units(&self) -> i128 {
        self.uncovered_units
    }

    /// A caller must first close the actual exposure, exhaust available cash and authenticate
    /// both the evidence and the position. Applying the returned position prevents a second write-off.
    pub fn from_flat_position(
        id: CaseId,
        evidence: DefaultEvidence,
        position: Position,
        funded_cash: i128,
    ) -> Result<(Self, Position, ClaimsDelta)> {
        evidence.policy.validate()?;
        position.validate()?;
        if evidence.policy.status != SettlementStatus::Pending
            || evidence.policy.market != id.market
            || evidence.policy.epoch != id.epoch
            || funded_cash != 0
            || position.q != 0
        {
            return Err(Error::Restricted);
        }
        let units = -(position.trading + position.funding);
        if units <= 0 || units != evidence.deficit {
            return Err(Error::NotInDefault);
        }
        let journal = ClaimsDelta::checked(units, 0, -units)?;
        Ok((
            Self {
                id,
                face_units: units,
                uncovered_units: units,
            },
            Position::default(),
            journal,
        ))
    }

    /// Apply only an independently finalized claim entitlement from the same market and epoch.
    /// The primitive has no access to claimant cash and accepts only flat, unpaid credit.
    pub fn impair(
        mut self,
        market: u32,
        epoch: u64,
        credit: Position,
        units: i128,
    ) -> Result<(Self, Position, ClaimsDelta)> {
        if market != self.id.market || epoch != self.id.epoch || credit.q != 0 {
            return Err(Error::Restricted);
        }
        let mut after = credit.validate()?.net_realized();
        let eligible = after.trading + after.funding;
        bounded(units, 1, self.uncovered_units.min(eligible))?;
        // Use the established trading-first order for extinguishing eligible categories.
        let trading = after.trading.min(units);
        after.trading -= trading;
        after.funding -= units - trading;
        self.uncovered_units -= units;
        Ok((
            self,
            after.validate()?,
            ClaimsDelta::checked(-units, 0, units)?,
        ))
    }
}

/// Governance limit on cumulative physical draws within a finalized funding epoch.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DrawBudget {
    pub funding_epoch: u64,
    pub limit_atoms: i128,
    pub drawn_atoms: i128,
}

impl DrawBudget {
    fn validate(self) -> Result<Self> {
        bounded(self.limit_atoms, 0, MAX_CASH)?;
        bounded(self.drawn_atoms, 0, self.limit_atoms)?;
        Ok(self)
    }

    fn current(mut self, finalized_epoch: u64) -> Result<Self> {
        self.validate()?;
        if finalized_epoch < self.funding_epoch {
            return Err(Error::Restricted);
        }
        if finalized_epoch > self.funding_epoch {
            self.funding_epoch = finalized_epoch;
            self.drawn_atoms = 0;
        }
        Ok(self)
    }

    fn charge(self, finalized_epoch: u64, atoms: i128) -> Result<Self> {
        let mut budget = self.current(finalized_epoch)?;
        bounded(atoms, 1, budget.limit_atoms - budget.drawn_atoms)?;
        budget.drawn_atoms += atoms;
        Ok(budget)
    }
}

/// Tokens are whole quote atoms. Market available resources use internal quote units.
/// The case reservation remains separate from available resources until its verified use.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InsuranceBalances {
    pub market: u32,
    pub custody_shard: u16,
    pub budget: DrawBudget,
    pub insurance_tokens: i128,
    pub insurance_funded: i128,
    pub custody_tokens: i128,
    pub available_units: i128,
    /// Backed and payable exclusively to this market's originating insurance vault.
    pub refund_units: i128,
}

impl InsuranceBalances {
    /// Maximum funded whole-token draw at this finalized epoch. A malformed source
    /// or regressing epoch is an error and cannot serve as evidence of exhaustion.
    pub fn drawable_atoms(self, finalized_funding_epoch: u64) -> Result<i128> {
        self.validate(0)?;
        let budget = self.budget.current(finalized_funding_epoch)?;
        Ok(self
            .insurance_funded
            .min(budget.limit_atoms - budget.drawn_atoms))
    }

    /// Checked physical draw shared by default cases and an atomic individual transfer.
    pub fn reserve(
        self,
        bound_units: i128,
        finalized_funding_epoch: u64,
    ) -> Result<(i128, Self, ClaimsDelta)> {
        self.validate(0)?;
        bounded(bound_units, 1, MAX_CASH * SCALE)?;
        let atoms = ceil_div(bound_units, SCALE)?;
        bounded(atoms, 1, self.insurance_funded)?;
        let budget = self.budget.charge(finalized_funding_epoch, atoms)?;
        let held = atoms * SCALE;
        let after = InsuranceBalances {
            budget,
            insurance_tokens: self.insurance_tokens - atoms,
            insurance_funded: self.insurance_funded - atoms,
            custody_tokens: self.custody_tokens + atoms,
            ..self
        }
        .validate(held)?;
        Ok((atoms, after, ClaimsDelta::checked(0, held, held)?))
    }

    pub(crate) fn release_reservation(
        self,
        held: i128,
        face_units: i128,
    ) -> Result<(Self, ClaimsDelta)> {
        self.validate(held)?;
        bounded(face_units, 1, held)?;
        let refundable_units = self.refund_units + held - face_units;
        let atoms = refundable_units / SCALE;
        let refund = atoms * SCALE;
        let after = InsuranceBalances {
            insurance_tokens: self.insurance_tokens + atoms,
            insurance_funded: self.insurance_funded + atoms,
            custody_tokens: self.custody_tokens - atoms,
            available_units: self.available_units + face_units,
            refund_units: refundable_units % SCALE,
            ..self
        }
        .validate(0)?;
        Ok((after, ClaimsDelta::checked(0, -refund, -refund)?))
    }

    fn validate(self, held_units: i128) -> Result<Self> {
        self.budget.validate()?;
        bounded(self.insurance_tokens, 0, i128::from(u64::MAX))?;
        bounded(
            self.insurance_funded,
            0,
            self.insurance_tokens.min(MAX_CASH),
        )?;
        bounded(self.custody_tokens, 0, i128::from(u64::MAX))?;
        let capacity = self.custody_tokens.min(MAX_CASH) * SCALE;
        bounded(held_units, 0, capacity)?;
        bounded(self.refund_units, 0, SCALE - 1)?;
        bounded(
            self.available_units,
            0,
            capacity - held_units - self.refund_units,
        )?;
        Ok(self)
    }
}

#[derive(Debug, PartialEq, Eq)]
pub struct InsuranceReservation {
    id: CaseId,
    bound_units: i128,
    injected_atoms: i128,
}

impl InsuranceReservation {
    pub fn held_units(&self) -> i128 {
        self.injected_atoms * SCALE
    }

    /// The enclosing action authenticates an unused case and derives the deficit bound.
    /// Move the full reservation or return an error. Unsolicited insurance tokens stay unallocated.
    pub fn draw(
        id: CaseId,
        balances: InsuranceBalances,
        bound_units: i128,
        finalized_funding_epoch: u64,
    ) -> Result<(Self, InsuranceBalances, ClaimsDelta)> {
        if id.epoch == 0
            || id.market != balances.market
            || id.custody_shard != balances.custody_shard
        {
            return Err(Error::Restricted);
        }
        let (atoms, after, draw) = balances.reserve(bound_units, finalized_funding_epoch)?;
        Ok((
            Self {
                id,
                bound_units,
                injected_atoms: atoms,
            },
            after,
            draw,
        ))
    }

    /// Release only the actual deficit to the market. Aggregate unused units with this
    /// fund's earlier backed refund. Return all complete atoms to the originating vault.
    pub fn settle(
        self,
        mut debt: WrittenOffDebt,
        balances: InsuranceBalances,
    ) -> Result<(WrittenOffDebt, InsuranceBalances, ClaimsDelta)> {
        let held = self.held_units();
        if balances.market != self.id.market
            || balances.custody_shard != self.id.custody_shard
            || debt.id != self.id
            || debt.uncovered_units != debt.face_units
            || debt.face_units > self.bound_units
        {
            return Err(Error::Restricted);
        }
        let (after, refund) = balances.release_reservation(held, debt.face_units)?;
        debt.uncovered_units = 0;
        Ok((debt, after, refund))
    }
}
