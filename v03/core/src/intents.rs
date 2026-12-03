//! Funded resting orders. Placement earmarks existing cash; it pays no fee and moves no custody.
use crate::risk::{funded_units, portfolio_funded, Health, Snapshot};
use crate::routing::Participant;
use crate::{
    bounded, ceil_div, validate_price, Error, Position, Result, MAX_CASH, MAX_LOTS, SCALE,
};

/// Extra initial margin and adverse execution loss on the signed size at the current mark.
/// Existing funded reservations remain deducted exactly once in the ordinary portfolio check.
fn placement_risk(
    funded_units: i128,
    other_reserved: i128,
    legs: &[(u32, Position, Snapshot)],
    market: u32,
    signed_lots: i128,
    limit_price: i128,
    reduce_only: bool,
) -> Result<(Health, i128)> {
    bounded(signed_lots, -MAX_LOTS, MAX_LOTS)?;
    if signed_lots == 0 {
        return Err(Error::Bounds);
    }
    validate_price(limit_price)?;
    let before = portfolio_funded(funded_units, other_reserved, legs)?;
    let i = legs
        .binary_search_by_key(&market, |row| row.0)
        .map_err(|_| Error::IncompletePortfolio)?;
    let (_, prior, snapshot) = legs[i];
    let next = prior.fill(signed_lots, limit_price, snapshot.index)?;
    if reduce_only && (prior.q * signed_lots >= 0 || signed_lots.abs() > prior.q.abs()) {
        return Err(Error::Restricted);
    }
    let mut proposed = legs.to_vec();
    proposed[i].1 = next;
    let after = portfolio_funded(funded_units, other_reserved, &proposed)?;
    let margin_increase = (after.initial_atoms - before.initial_atoms).max(0);
    let additional_loss = ceil_div((before.eligible - after.eligible).max(0), SCALE)?;
    Ok((
        before,
        bounded(margin_increase + additional_loss, 0, MAX_CASH)?,
    ))
}

/// Signed economic terms used to establish the placement reservation.
pub struct Placement {
    pub market: u32,
    pub signed_lots: i128,
    pub limit_price: i128,
    pub max_fee: u64,
    pub reduce_only: bool,
}

impl Placement {
    pub fn reserve(&self, trader: Participant<'_>, generation: u64) -> Result<(Order, u64)> {
        if !self.reduce_only && !trader.restricted_markets.is_empty() {
            return Err(Error::Restricted);
        }
        let (before, risk) = placement_risk(
            funded_units(trader.cash.into(), trader.funded_fraction.into())?,
            trader.reserved.into(),
            trader.legs,
            self.market,
            self.signed_lots,
            self.limit_price,
            self.reduce_only,
        )?;
        let order = Order::place(
            self.signed_lots
                .unsigned_abs()
                .try_into()
                .map_err(|_| Error::Bounds)?,
            risk.try_into().map_err(|_| Error::Bounds)?,
            self.max_fee,
            generation,
            trader
                .cash
                .checked_sub(trader.reserved)
                .ok_or(Error::Debt)?,
        )?;
        let held = order.held()?;
        if !self.reduce_only
            && !before.admits(i128::from(held) + i128::from(trader.extra_risk_reservation))?
        {
            return Err(Error::Minimum);
        }
        Ok((
            order,
            trader.reserved.checked_add(held).ok_or(Error::Arithmetic)?,
        ))
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Status {
    Open,
    Filled,
    Cancelled,
    Expired,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Trigger {
    Limit,
    AtOrAbove(i128),
    AtOrBelow(i128),
}
impl Trigger {
    pub fn reached(self, mark: i128) -> Result<bool> {
        validate_price(mark)?;
        match self {
            Self::Limit => Ok(true),
            Self::AtOrAbove(p) => {
                validate_price(p)?;
                Ok(mark >= p)
            }
            Self::AtOrBelow(p) => {
                validate_price(p)?;
                Ok(mark <= p)
            }
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Order {
    pub revision: u64,
    pub generation: u64,
    pub placed_lots: u64,
    pub placed_risk_atoms: u64,
    pub remaining: u64,
    pub risk_atoms: u64,
    pub fee_left: u64,
    pub status: Status,
}

/// The authenticated order state used to evaluate a candidate allocation.
#[derive(Clone, Copy)]
pub struct Chunk {
    pub order: Order,
    pub revision: u64,
    pub generation: u64,
    pub lots: u64,
    pub partial: bool,
    pub buy: bool,
    pub gross_price_subatoms: u64,
}

impl Chunk {
    pub fn settlement(self, gross: u64, fee: u64, aggregate: u64) -> Result<(Order, u64)> {
        let actual = u128::from(gross) * crate::PRICE_SUBATOMS_PER_ATOM as u128;
        let limit = u128::from(self.gross_price_subatoms) * u128::from(self.lots);
        if (self.buy && actual > limit) || (!self.buy && actual < limit) {
            return Err(Error::Minimum);
        }
        self.order.fill(
            self.revision,
            self.generation,
            self.lots,
            fee,
            aggregate,
            self.partial,
        )
    }
}

impl Order {
    pub(crate) fn place(
        lots: u64,
        risk_atoms: u64,
        max_fee: u64,
        generation: u64,
        free_cash: u64,
    ) -> Result<Self> {
        bounded(lots.into(), 1, MAX_LOTS)?;
        bounded(free_cash.into(), 0, MAX_CASH)?;
        if generation == 0 || max_fee == 0 {
            return Err(Error::Bounds);
        }
        let order = Self {
            revision: 1,
            generation,
            placed_lots: lots,
            placed_risk_atoms: risk_atoms,
            remaining: lots,
            risk_atoms,
            fee_left: max_fee,
            status: Status::Open,
        };
        if order.held()? > free_cash {
            return Err(Error::Minimum);
        }
        Ok(order)
    }
    pub fn held(self) -> Result<u64> {
        self.risk_atoms
            .checked_add(self.fee_left)
            .ok_or(Error::Arithmetic)
    }
    fn active(self, expected: u64) -> Result<()> {
        if self.status != Status::Open || self.revision != expected || self.remaining == 0 {
            return Err(Error::Restricted);
        }
        Ok(())
    }
    /// The account owns one aggregate reservation. Every terminal transition releases
    /// exactly this order's cash once, even when another order holds the same amount.
    pub fn cancel(self, expected: u64, aggregate: u64, expired: bool) -> Result<(Self, u64)> {
        self.active(expected)?;
        let other = aggregate
            .checked_sub(self.held()?)
            .ok_or(Error::Arithmetic)?;
        Ok((
            Self {
                revision: self.revision.checked_add(1).ok_or(Error::Arithmetic)?,
                remaining: 0,
                risk_atoms: 0,
                fee_left: 0,
                status: if expired {
                    Status::Expired
                } else {
                    Status::Cancelled
                },
                ..self
            },
            other,
        ))
    }
    /// This plan must commit together with the real route. Pass its returned aggregate
    /// into ordinary fill admission so other orders' cash stays unavailable throughout.
    pub fn full_fill(
        self,
        expected: u64,
        generation: u64,
        quantity: u64,
        actual_fee: u64,
        aggregate: u64,
    ) -> Result<(Self, u64)> {
        self.fill(expected, generation, quantity, actual_fee, aggregate, false)
    }

    pub fn fill(
        self,
        expected: u64,
        generation: u64,
        quantity: u64,
        actual_fee: u64,
        aggregate: u64,
        allow_partial: bool,
    ) -> Result<(Self, u64)> {
        self.active(expected)?;
        if generation != self.generation
            || quantity == 0
            || quantity > self.remaining
            || (!allow_partial && quantity != self.remaining)
            || actual_fee == 0
            || actual_fee > self.fee_left
            || self.remaining > self.placed_lots
        {
            return Err(Error::Restricted);
        }
        let other = aggregate
            .checked_sub(self.held()?)
            .ok_or(Error::Arithmetic)?;
        let remaining = self.remaining - quantity;
        // Use the original numerator and denominator on every fill. Repeated rounding
        // of the previous chunk could otherwise increase the final lot's reservation.
        let risk_atoms = u64::try_from(
            (u128::from(self.placed_risk_atoms) * u128::from(remaining))
                .div_ceil(self.placed_lots.into()),
        )
        .map_err(|_| Error::Arithmetic)?;
        let fee_left = if remaining == 0 {
            0
        } else {
            self.fee_left - actual_fee
        };
        let next = Self {
            revision: self.revision.checked_add(1).ok_or(Error::Arithmetic)?,
            remaining,
            risk_atoms,
            fee_left,
            status: if remaining == 0 {
                Status::Filled
            } else {
                Status::Open
            },
            ..self
        };
        Ok((
            next,
            other.checked_add(next.held()?).ok_or(Error::Arithmetic)?,
        ))
    }

    /// Replacing uses the current authenticated portfolio and only the old order's
    /// funds. Failure leaves the original revision and its reservation available.
    pub fn replace(
        self,
        expected: u64,
        generation: u64,
        terms: &Placement,
        mut trader: Participant<'_>,
    ) -> Result<(Self, u64)> {
        if self.generation != generation {
            return Err(Error::Restricted);
        }
        let (cancelled, other) = self.cancel(expected, trader.reserved, false)?;
        trader.reserved = other;
        let (new, total) = terms.reserve(trader, generation)?;
        Ok((
            Self {
                revision: cancelled.revision,
                ..new
            },
            total,
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn snapshot(mark: i128) -> Snapshot {
        Snapshot {
            price: mark * SCALE,
            index: 0,
            maintenance_bps: 500,
            initial_bps: 1000,
        }
    }
    #[test]
    fn approved_eleven_then_twenty_nine_uses_no_sibling_reservation() {
        let first = [(1, Position::default(), snapshot(100))];
        let later = [(1, Position::default(), snapshot(80))];
        let risk = placement_risk(40 * SCALE, 0, &first, 1, 1, 100 * SCALE, false)
            .unwrap()
            .1;
        assert_eq!(risk, 10);
        assert_eq!(
            placement_risk(40 * SCALE, 0, &later, 1, 1, 100 * SCALE, false).map(|(_, r)| r),
            Ok(28)
        );
        let order = Order::place(1, risk as u64, 1, 1, 40).unwrap();
        assert_eq!(order.held(), Ok(11));
        let after = order.full_fill(1, 1, 1, 1, 23).unwrap();
        assert_eq!((after.0.status, after.1), (Status::Filled, 12));
        assert!(after.0.cancel(1, 12, false).is_err());
        use crate::routing::{plan_route, Candidate, Execution, Limits, Quote};
        let trader = Participant {
            id: [1; 32],
            cash: 40,
            funded_fraction: 0,
            reserved: after.1,
            extra_risk_reservation: 0,
            base_limit: 1,
            restricted_markets: &[],
            legs: &later,
        };
        let maker = Participant {
            id: [2; 32],
            cash: 100,
            reserved: 0,
            ..trader
        };
        let candidate = Candidate {
            id: 1,
            authority_epoch: 1,
            control_epoch: 1,
            shape_epoch: 1,
            depth_epoch: 1,
        };
        let limits = Limits {
            candidates: [candidate],
            buy: true,
            quantity: 1,
            all_in: 101,
            max_fee: 1,
            execution: Execution::Best,
        };
        let quote = [Quote {
            candidate,
            live: true,
            lots: 1,
            gross_atoms: 100,
        }];
        assert!(matches!(
            plan_route(1, 0, &limits, quote, trader, [maker]),
            Err(Error::Minimum)
        ));
        let fill = plan_route(
            1,
            0,
            &limits,
            quote,
            Participant { cash: 41, ..trader },
            [maker],
        )
        .unwrap();
        assert_eq!(
            (
                fill.trader.cash,
                fill.trader.after.eligible,
                fill.trader.after.initial_atoms
            ),
            (40, 8 * SCALE, 8)
        );
        assert_eq!(fill.trader.position.q, -fill.makers[0].unwrap().position.q);
        assert_eq!(fill.totals.fee_atoms, 1);
        assert_eq!(order.full_fill(2, 1, 1, 1, 23), Err(Error::Restricted));
        assert_eq!(order.full_fill(1, 2, 1, 1, 23), Err(Error::Restricted));
        assert_eq!(order.cancel(1, 23, true).unwrap().1, 12);
    }

    #[test]
    fn placement_cannot_spend_funds_allocated_to_a_different_market() {
        let s = snapshot(100);
        let existing = Position::default().fill(1, s.price, 0).unwrap();
        let rows = [(1, Position::default(), s), (2, existing, s)];
        let trader = Participant {
            id: [1; 32],
            cash: 25,
            reserved: 5,
            funded_fraction: 0,
            extra_risk_reservation: 0,
            base_limit: 10,
            restricted_markets: &[],
            legs: &rows,
        };
        let placement = Placement {
            market: 1,
            signed_lots: 1,
            limit_price: s.price,
            max_fee: 1,
            reduce_only: false,
        };
        assert_eq!(placement.reserve(trader, 1), Err(Error::Minimum));
        assert_eq!(
            placement
                .reserve(Participant { cash: 26, ..trader }, 1)
                .unwrap()
                .1,
            16
        );
        assert_eq!(
            placement.reserve(
                Participant {
                    restricted_markets: &[2],
                    ..trader
                },
                1
            ),
            Err(Error::Restricted)
        );
    }

    #[test]
    fn partials_retain_the_original_basis_and_unspent_fee_ceiling() {
        let order = Order::place(2, 20, 2, 3, 22).unwrap();
        let (next, aggregate) = order.fill(1, 3, 1, 1, 34, true).unwrap();
        assert_eq!(
            (
                next.remaining,
                next.risk_atoms,
                next.fee_left,
                next.held(),
                aggregate
            ),
            (1, 10, 1, Ok(11), 23)
        );
        assert!(order.fill(1, 3, 1, 1, 34, false).is_err());
        assert!(next.fill(1, 3, 1, 1, 23, true).is_err());
        assert_eq!(next.full_fill(2, 3, 1, 1, aggregate).unwrap().1, 12);
        let order = Order::place(4, 2, 4, 1, 6).unwrap();
        let (three, a) = order.fill(1, 1, 1, 1, 6, true).unwrap();
        let (two, b) = three.fill(2, 1, 1, 1, a, true).unwrap();
        assert_eq!((two.risk_atoms, b), (1, 3));
        assert_eq!(
            order.fill(1, 1, 2, 2, 6, true).unwrap().0.held(),
            two.held()
        );
    }

    #[test]
    fn stops_and_protective_orders_bind_direction_and_current_mark() {
        let s = snapshot(100);
        let short = Position::default().fill(-2, s.price, s.index).unwrap();
        assert_eq!(
            placement_risk(100 * SCALE, 0, &[(1, short, s)], 1, 1, s.price, true).map(|(_, r)| r),
            Ok(0)
        );
        assert_eq!(
            placement_risk(100 * SCALE, 0, &[(1, short, s)], 1, 3, s.price, true),
            Err(Error::Restricted)
        );
        assert_eq!(
            Trigger::AtOrBelow(80 * SCALE).reached(81 * SCALE),
            Ok(false)
        );
        assert_eq!(Trigger::AtOrBelow(80 * SCALE).reached(80 * SCALE), Ok(true));
        assert_eq!(
            Trigger::AtOrAbove(100 * SCALE).reached(100 * SCALE),
            Ok(true)
        );
    }
}
