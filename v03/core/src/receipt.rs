//! Frozen cohort equity and the disjoint funded reserves required to transfer a generation.
//! A quotation does not change custody, risk membership, or authorize a takeover.
use crate::risk::{fully_breached, receipt_bounds, Snapshot};
use crate::{bounded, ceil_div, Error, Result, MAX_CASH, MAX_LOTS, SCALE};

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Bounds {
    pub equity: i128,
    pub claims: i128,
    pub deficit: i128,
    pub exact_deficit: bool,
}

impl Bounds {
    /// All quantities use the snapshot's quote units. The canonical key is W/Q in [a,b).
    pub fn from_interval(q: i128, w: i128, a: i128, b: i128, snapshot: Snapshot) -> Result<Self> {
        bounded(q, -MAX_LOTS, MAX_LOTS)?;
        if q == 0 || !fully_breached(q > 0, a, b, snapshot)? {
            return Err(Error::Restricted);
        }
        let at_a = q.checked_mul(a).ok_or(Error::Arithmetic)?;
        let at_b = q.checked_mul(b).ok_or(Error::Arithmetic)?;
        if !(if q > 0 {
            at_a <= w && w < at_b
        } else {
            at_b < w && w <= at_a
        }) {
            return Err(Error::Bounds);
        }
        let y = snapshot
            .price
            .checked_sub(snapshot.index)
            .ok_or(Error::Arithmetic)?;
        let equity = q
            .checked_mul(y)
            .and_then(|value| value.checked_sub(w))
            .ok_or(Error::Arithmetic)?;
        let (r, d) = receipt_bounds(q, a, b, y)?;
        if d == 0 {
            return Ok(Self {
                equity,
                claims: equity,
                deficit: 0,
                exact_deficit: true,
            });
        }
        if r == 0 {
            return Ok(Self {
                equity,
                claims: 0,
                deficit: equity.checked_neg().ok_or(Error::Arithmetic)?,
                exact_deficit: true,
            });
        }
        Ok(Self {
            equity,
            claims: r.min(equity.checked_add(d).ok_or(Error::Arithmetic)?),
            deficit: d,
            exact_deficit: false,
        })
    }

    /// The insurance allowance counts gross whole atoms drawn even when part is later refunded.
    fn reserve(
        self,
        cash_units: i128,
        pool_units: i128,
        insurance_atoms: i128,
    ) -> Result<Reserves> {
        bounded(cash_units, 0, MAX_CASH * SCALE)?;
        bounded(pool_units, 0, MAX_CASH * SCALE)?;
        bounded(insurance_atoms, 0, MAX_CASH)?;
        bounded(self.claims, 0, MAX_CASH * SCALE)?;
        bounded(self.deficit, 0, MAX_CASH * SCALE)?;
        let draw_atoms = ceil_div(self.deficit, SCALE)?;
        if draw_atoms > insurance_atoms {
            return Err(Error::InsuranceCapacity);
        }
        let drawn = draw_atoms * SCALE;
        let refund = if self.exact_deficit {
            drawn - self.deficit
        } else {
            drawn
        };
        let total = pool_units + cash_units + drawn;
        let available = total - self.claims - refund;
        if available < 0 {
            return Err(Error::Minimum);
        }
        bounded(total, 0, MAX_CASH * SCALE)?;
        Ok(Reserves {
            draw_atoms,
            claim_units: self.claims,
            refund_units: refund,
            available_units: available,
        })
    }
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Reserves {
    pub draw_atoms: i128,
    pub claim_units: i128,
    pub refund_units: i128,
    pub available_units: i128,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Receipt {
    bounds: Bounds,
    reserves: Reserves,
    remaining: u32,
    signed_remaining: i128,
    paid_units: i128,
    written_off_units: i128,
}

/// Mutable counters held by the settlement account for one immutable receipt.
#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Progress {
    pub members_left: u32,
    pub signed_remaining: i128,
    pub paid_units: i128,
    pub written_off_units: i128,
}

/// Financial plan only. Clearing must authenticate membership, post the real tokens,
/// admit the funded receiver and advance the generation in the same transaction.
impl Receipt {
    pub fn progress(&self) -> Progress {
        Progress {
            members_left: self.remaining,
            signed_remaining: self.signed_remaining,
            paid_units: self.paid_units,
            written_off_units: self.written_off_units,
        }
    }

    /// Restore canonical progress against the original commit. Callers must bind both accounts
    /// to the same generation and reject finalized settlements before applying another write.
    pub fn resume(mut self, saved: Progress) -> Result<Self> {
        if self.paid_units != 0
            || self.written_off_units != 0
            || self.signed_remaining != self.bounds.equity
        {
            return Err(Error::Restricted);
        }
        bounded(saved.paid_units, 0, self.bounds.claims)?;
        bounded(saved.written_off_units, 0, self.bounds.deficit)?;
        if saved.members_left > self.remaining
            || (saved.members_left == self.remaining
                && (saved.written_off_units != 0 || saved.paid_units != 0))
            || (saved.members_left == 0 && saved.signed_remaining != 0)
            || self
                .bounds
                .equity
                .checked_sub(saved.paid_units)
                .and_then(|e| e.checked_add(saved.written_off_units))
                != Some(saved.signed_remaining)
        {
            return Err(Error::Bounds);
        }
        self.remaining = saved.members_left;
        self.signed_remaining = saved.signed_remaining;
        self.paid_units = saved.paid_units;
        self.written_off_units = saved.written_off_units;
        Ok(self)
    }

    pub fn bounds(&self) -> Bounds {
        self.bounds
    }
    pub fn reserves(&self) -> Reserves {
        self.reserves
    }
    pub fn remaining(&self) -> u32 {
        self.remaining
    }
    pub fn signed_remaining(&self) -> i128 {
        self.signed_remaining
    }
    pub fn commit(
        cell: crate::cohort::FundedCohort,
        lower: i128,
        upper: i128,
        snapshot: Snapshot,
        pool_units: i128,
        insurance_atoms: i128,
    ) -> Result<(Self, crate::settlement::ClaimsDelta)> {
        if cell.members == 0
            || cell.generation == 0
            || u128::from(cell.members) > cell.q.unsigned_abs()
        {
            return Err(Error::Bounds);
        }
        let cash = i128::try_from(cell.cash).map_err(|_| Error::Arithmetic)?;
        let bounds = Bounds::from_interval(cell.q, cell.w, lower, upper, snapshot)?;
        let reserves = bounds.reserve(cash, pool_units, insurance_atoms)?;
        let injection = reserves.draw_atoms * SCALE;
        let journal = crate::settlement::ClaimsDelta::checked(cash, cash + injection, injection)?;
        Ok((
            Self {
                bounds,
                reserves,
                remaining: cell.members,
                signed_remaining: bounds.equity,
                paid_units: 0,
                written_off_units: 0,
            },
            journal,
        ))
    }

    /// The canonical position record must identify this generation and be retired atomically.
    pub fn materialize(mut self, equity: i128) -> Result<(Self, crate::settlement::ClaimsDelta)> {
        if self.remaining == 0 {
            return Err(Error::Restricted);
        }
        let paid = equity.max(0);
        let cancelled = equity.min(0).checked_neg().ok_or(Error::Arithmetic)?;
        self.paid_units = self.paid_units.checked_add(paid).ok_or(Error::Arithmetic)?;
        self.written_off_units = self
            .written_off_units
            .checked_add(cancelled)
            .ok_or(Error::Arithmetic)?;
        if self.paid_units > self.bounds.claims || self.written_off_units > self.bounds.deficit {
            return Err(Error::Bounds);
        }
        self.signed_remaining = self
            .signed_remaining
            .checked_sub(equity)
            .ok_or(Error::Arithmetic)?;
        self.remaining -= 1;
        if self.remaining == 0 && self.signed_remaining != 0 {
            return Err(Error::Bounds);
        }
        Ok((
            self,
            crate::settlement::ClaimsDelta::checked(cancelled - paid, -paid, -cancelled)?,
        ))
    }

    /// Reclassify excess claim/refund reserves locally, and join only this insurance
    /// source's refundable remainder. Only actual whole-atom refunds reduce S and X.
    pub fn finalize(self, prior_refund: i128) -> Result<Finalization> {
        bounded(prior_refund, 0, SCALE - 1)?;
        if self.remaining != 0 || self.signed_remaining != 0 {
            return Err(Error::Restricted);
        }
        if self.bounds.exact_deficit && self.written_off_units != self.bounds.deficit {
            return Err(Error::Bounds);
        }
        let refund = self.reserves.draw_atoms * SCALE - self.written_off_units;
        if refund < 0 || refund > self.reserves.refund_units {
            return Err(Error::Bounds);
        }
        let combined = prior_refund + refund;
        let atoms = combined / SCALE;
        Ok(Finalization {
            release_units: self.reserves.claim_units - self.paid_units + self.reserves.refund_units
                - refund,
            refund_atoms: atoms,
            source_units: combined % SCALE,
            journal: crate::settlement::ClaimsDelta::checked(0, -atoms * SCALE, -atoms * SCALE)?,
        })
    }
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Finalization {
    /// Release into available resources in this receipt's market and custody shard.
    pub release_units: i128,
    pub refund_atoms: i128,
    pub source_units: i128,
    pub journal: crate::settlement::ClaimsDelta,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Generation {
    pub market: u32,
    pub custody_shard: u16,
    pub risk_shard: u16,
    pub short: bool,
    pub page: i64,
    pub offset: u8,
    pub incarnation: u64,
    pub generation: u64,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct Closure {
    pub origin: Generation,
    pub snapshot: Snapshot,
    pub receiver_after: crate::Position,
    pub receipt: Receipt,
    pub width: i128,
}

/// A canonical record and the untouched position are both authenticated by the adapter.
#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct FrozenMember {
    pub origin: Generation,
    pub position: crate::Position,
    pub funded_units: i128,
    pub reserved_atoms: i128,
}

impl Closure {
    pub fn plan(
        origin: Generation,
        width: i128,
        cell: crate::cohort::FundedCohort,
        snapshot: Snapshot,
        policy: crate::default::MarketPolicy,
        receiver: crate::takeover::Receiver,
        receiver_fraction: i128,
        available: i128,
        insurance_atoms: i128,
    ) -> Result<(Self, crate::settlement::ClaimsDelta)> {
        use crate::default::SettlementStatus;
        policy.validate()?;
        if origin.incarnation == 0
            || origin.offset >= 64
            || origin.generation != cell.generation
            || origin.short != (cell.q < 0)
            || policy.market != origin.market
            || policy.status != SettlementStatus::Normal
        {
            return Err(Error::Restricted);
        }
        bounded(width, 1, crate::MAX_PRICE)?;
        let tick = i128::from(origin.page) * 64 + i128::from(origin.offset);
        let lower = tick.checked_mul(width).ok_or(Error::Arithmetic)?;
        let upper = lower.checked_add(width).ok_or(Error::Arithmetic)?;
        let (receipt, journal) =
            Receipt::commit(cell, lower, upper, snapshot, available, insurance_atoms)?;
        let receiver_after = receiver
            .accept(origin.market, snapshot, cell.q, receiver_fraction)
            .map_err(|e| match e {
                Error::Minimum | Error::Bounds => Error::ReceiverCapacity,
                other => other,
            })?;
        Ok((
            Self {
                origin,
                snapshot,
                receiver_after,
                receipt,
                width,
            },
            journal,
        ))
    }
    /// Consume a membership marker from the old generation, even after the active page has been reused.
    /// The position adapter commits the cleared marker and this new receipt atomically.
    pub fn materialize(
        &mut self,
        member: &mut Option<FrozenMember>,
    ) -> Result<(i128, crate::settlement::ClaimsDelta)> {
        self.receipt
            .materialize_member(self.origin, self.width, self.snapshot, member)
    }
}

impl Receipt {
    /// Authenticate a retained marker against the immutable closure before spending its reserve.
    pub fn materialize_member(
        &mut self,
        origin: Generation,
        width: i128,
        snapshot: Snapshot,
        member: &mut Option<FrozenMember>,
    ) -> Result<(i128, crate::settlement::ClaimsDelta)> {
        use crate::risk::FundedContribution;
        let row = member.ok_or(Error::Restricted)?;
        if row.origin != origin || row.reserved_atoms != 0 || (row.position.q < 0) != origin.short {
            return Err(Error::Restricted);
        }
        let contribution = FundedContribution::from_funded(row.position, row.funded_units)?;
        let (_, page, offset) = contribution.tick(width)?;
        if page != i128::from(origin.page) || offset != origin.offset {
            return Err(Error::Restricted);
        }
        let equity = row.funded_units + crate::risk::net_claim(row.position, snapshot)?;
        let (next, delta) = self.materialize(equity)?;
        *self = next;
        *member = None;
        Ok((equity.max(0), delta))
    }
}

#[derive(Debug, Clone, Copy, Eq, PartialEq)]
pub struct CohortCash {
    pub units: i128,
    pub whole_atoms: u64,
}

impl CohortCash {
    fn validate(self, members: u32) -> Result<Self> {
        bounded(self.units, 0, MAX_CASH * SCALE)?;
        let residuals = self.units - i128::from(self.whole_atoms) * SCALE;
        bounded(residuals, 0, i128::from(members) * (SCALE - 1))?;
        if members == 0 && self.units != 0 {
            return Err(Error::Bounds);
        }
        Ok(self)
    }

    /// `old` and `new` are the exact contributions of distinct authenticated member records.
    /// Whole active cash must be rounded per member, never once for the cell as a whole.
    pub fn after_movements(
        self,
        before_members: u32,
        after_members: u32,
        changes: &[crate::cohort::FundedMemberChange],
    ) -> Result<Self> {
        self.validate(before_members)?;
        let mut whole = i128::from(self.whole_atoms);
        let mut exact = self.units;
        let mut count = i64::from(before_members);
        for change in changes {
            for (sign, m) in [(-1, change.before.map(|p| p.0)), (1, change.after)] {
                if let Some(m) = m {
                    bounded(m.cash, 0, MAX_CASH * SCALE)?;
                    exact = exact.checked_add(sign * m.cash).ok_or(Error::Arithmetic)?;
                    whole = whole
                        .checked_add(sign * (m.cash / SCALE))
                        .ok_or(Error::Arithmetic)?;
                    count = count.checked_add(sign as i64).ok_or(Error::Arithmetic)?;
                }
            }
        }
        if count != i64::from(after_members) {
            return Err(Error::Bounds);
        }
        Self {
            units: exact,
            whole_atoms: u64::try_from(whole).map_err(|_| Error::Bounds)?,
        }
        .validate(after_members)
    }

    /// Fractions were already physically backed in settlement. Only whole member cash and
    /// a successful SPL insurance draw increase the custody shard's settlement atom total.
    pub fn reclassify(
        self,
        members: u32,
        active: u64,
        settlement: u64,
        draw_atoms: u64,
    ) -> Result<(u64, u64)> {
        self.validate(members)?;
        let active = active.checked_sub(self.whole_atoms).ok_or(Error::Minimum)?;
        let settlement = settlement
            .checked_add(self.whole_atoms)
            .and_then(|x| x.checked_add(draw_atoms))
            .ok_or(Error::Arithmetic)?;
        Ok((active, settlement))
    }
}
