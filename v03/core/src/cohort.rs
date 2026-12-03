//! Primary-cohort membership arithmetic for the fixed risk-page wire record.
use crate::risk::RiskContribution;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct RiskCohort<const SUBATOM_CASH: bool> {
    pub members: u32,
    pub generation: u64,
    pub q: i128,
    pub w: i128,
    pub cash: u128,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    Membership,
    MemberCount,
    BaseCapacity,
    Arithmetic,
}

#[derive(Clone, Copy, Debug)]
pub struct RiskMemberChange<const SUBATOM_CASH: bool> {
    pub before: Option<(RiskContribution<SUBATOM_CASH>, u64)>,
    pub after: Option<RiskContribution<SUBATOM_CASH>>,
}

pub type Cohort = RiskCohort<false>;
pub type MemberChange = RiskMemberChange<false>;
pub type FundedCohort = RiskCohort<true>;
pub type FundedMemberChange = RiskMemberChange<true>;

impl<const SUBATOM_CASH: bool> RiskCohort<SUBATOM_CASH> {
    /// Changes belong to distinct canonical position records. Their old membership
    /// is authenticated by clearing. An incumbent that stays in this cell keeps its generation.
    pub fn apply(
        self,
        changes: &[RiskMemberChange<SUBATOM_CASH>],
        cap: u64,
    ) -> Result<Self, Error> {
        if changes.is_empty() || changes.len() > 3 {
            return Err(Error::MemberCount);
        }
        let mut next = self;
        let mut retained = false;
        for change in changes {
            if let Some((old, generation)) = change.before {
                next = next.remove_inner(old, generation)?;
                retained |= change.after.is_some();
            } else if change.after.is_none() {
                return Err(Error::Membership);
            }
        }
        for change in changes {
            if let Some(new) = change.after {
                if self.q != 0 && self.q.signum() != new.q.signum() {
                    return Err(Error::Membership);
                }
                next = next.insert_inner(new, cap, retained)?;
            }
        }
        next.admit()
    }
    fn consistent(self) -> bool {
        if self.members == 0 {
            self.q == 0 && self.w == 0 && self.cash == 0
        } else {
            self.generation > 0 && self.q != 0
        }
    }

    /// Insert never changes an occupied generation. Reoccupying a previously empty
    /// cell consumes a new generation, even if the same position returns.
    pub fn insert(self, value: RiskContribution<SUBATOM_CASH>, cap: u64) -> Result<Self, Error> {
        self.insert_inner(value, cap, false)?.admit()
    }
    fn insert_inner(
        mut self,
        value: RiskContribution<SUBATOM_CASH>,
        cap: u64,
        retained: bool,
    ) -> Result<Self, Error> {
        if !self.consistent()
            || value.q == 0
            || value.cash < 0
            || (self.members > 0 && self.q.signum() != value.q.signum())
        {
            return Err(Error::Membership);
        }
        if self.members == 0 && !retained {
            self.generation = self.generation.checked_add(1).ok_or(Error::Arithmetic)?;
        }
        self.members = self.members.checked_add(1).ok_or(Error::MemberCount)?;
        self.q = self.q.checked_add(value.q).ok_or(Error::Arithmetic)?;
        if self.q.unsigned_abs() > u128::from(cap) {
            return Err(Error::BaseCapacity);
        }
        self.w = self.w.checked_add(value.w).ok_or(Error::Arithmetic)?;
        self.cash = self
            .cash
            .checked_add(value.cash as u128)
            .ok_or(Error::Arithmetic)?;
        Ok(self)
    }
    pub fn remove(
        self,
        value: RiskContribution<SUBATOM_CASH>,
        generation: u64,
    ) -> Result<Self, Error> {
        self.remove_inner(value, generation)?.admit()
    }
    fn remove_inner(
        mut self,
        value: RiskContribution<SUBATOM_CASH>,
        generation: u64,
    ) -> Result<Self, Error> {
        if !self.consistent()
            || self.members == 0
            || self.generation != generation
            || value.q == 0
            || value.cash < 0
            || self.q.signum() != value.q.signum()
        {
            return Err(Error::Membership);
        }
        let sign = self.q.signum();
        self.members -= 1;
        self.q = self.q.checked_sub(value.q).ok_or(Error::Arithmetic)?;
        self.w = self.w.checked_sub(value.w).ok_or(Error::Arithmetic)?;
        self.cash = self
            .cash
            .checked_sub(value.cash as u128)
            .ok_or(Error::Arithmetic)?;
        if !self.consistent() || (self.members > 0 && self.q.signum() != sign) {
            return Err(Error::Membership);
        }
        Ok(self)
    }
    fn admit(self) -> Result<Self, Error> {
        if cfg!(feature = "fine-index") {
            crate::funding::aggregate_envelope(self.q, self.w).map_err(|_| Error::BaseCapacity)?;
        }
        Ok(self)
    }
    pub fn occupancy(self, previous: u64, offset: u8) -> Result<u64, Error> {
        if offset >= 64 || !self.consistent() {
            return Err(Error::Membership);
        }
        let mask = 1u64 << offset;
        Ok(if self.members == 0 {
            previous & !mask
        } else {
            previous | mask
        })
    }
}
