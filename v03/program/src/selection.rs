//! Execution-time economic selection over account snapshots validated by clearing.
use maker_interface::{
    canonical::{ExecutionCurve, LiquidityShape},
    routing::{select_with_filters, Allocation, Order, VenueFilters},
    QuoteError,
};
use rivalt_v03_core::{
    risk::portfolio,
    routing::{plan_route, Candidate, Execution, Fills, Limits, Participant, Quote},
    Error as Finance,
};

#[derive(Debug, PartialEq, Eq)]
pub enum Refusal {
    Quote(QuoteError),
    Finance(Finance),
    Binding,
    NoFill,
}
impl From<QuoteError> for Refusal {
    fn from(err: QuoteError) -> Self {
        Self::Quote(err)
    }
}

#[derive(Clone, Copy)]
pub struct Book<'a> {
    pub current: Candidate,
    pub shape: &'a LiquidityShape,
    pub anchor: u64,
    pub consumed: u64,
    pub live: bool,
}

pub struct Selected {
    pub allocation: Allocation,
    pub fills: Fills<3>,
}

/// An unavailable quote may lose to another candidate. Integrity errors in
/// structural account identity, economic state or portfolio coverage abort the request.
pub fn select(
    market: u32,
    reference_atoms: u64,
    limits: &Limits<3>,
    trader: Participant<'_>,
    makers: [Participant<'_>; 3],
    books: [Book<'_>; 3],
    filters: VenueFilters,
) -> Result<Selected, Refusal> {
    let side = u8::from(!limits.buy);
    if !matches!(limits.execution, Execution::Best) {
        return Err(Refusal::Binding);
    }
    let mut curves = [None; 3];
    let target = |a: &Participant<'_>| {
        portfolio(a.cash.into(), a.reserved.into(), a.legs).map_err(Refusal::Finance)?;
        let i = a
            .legs
            .binary_search_by_key(&market, |row| row.0)
            .map_err(|_| Refusal::Binding)?;
        Ok::<_, Refusal>(a.legs[i])
    };
    let (_, _, snapshot) = target(&trader)?;
    for (i, book) in books.iter().enumerate() {
        if book.current.id != limits.candidates[i].id
            || makers[i].id == trader.id
            || makers[..i].iter().any(|other| other.id == makers[i].id)
            || (i > 0 && book.current.id <= books[i - 1].current.id)
        {
            return Err(Refusal::Binding);
        }
        let (_, inventory, maker_snapshot) = target(&makers[i])?;
        if snapshot != maker_snapshot {
            return Err(Refusal::Binding);
        }
        if book.live && book.current == limits.candidates[i] {
            curves[i] = Some(ExecutionCurve::new(
                book.shape,
                book.anchor,
                side,
                i64::try_from(inventory.q).map_err(|_| Refusal::Binding)?,
                book.consumed,
            )?);
        }
    }
    let evaluate = |a: &Allocation| {
        let quotes = core::array::from_fn(|i| Quote {
            candidate: books[i].current,
            live: books[i].live,
            lots: a.lots[i],
            gross_atoms: a.amounts[i],
        });
        plan_route(market, limits, quotes, trader, makers)
    };
    let order = Order {
        side,
        lots: limits.quantity,
        reference: reference_atoms,
        all_in_limit: limits.all_in,
        max_fee: limits.max_fee,
    };
    let mut winning = None;
    let allocation = select_with_filters(order, curves, filters, |a| match evaluate(a) {
        Ok(fills) => {
            winning = Some(fills);
            Ok(true)
        }
        Err(Finance::Minimum | Finance::Debt | Finance::Bounds) => Ok(false),
        Err(e) => Err(Refusal::Finance(e)),
    })?
    .ok_or(Refusal::NoFill)?;
    let fills = winning.ok_or(Refusal::NoFill)?;
    if fills.totals.gross_atoms != allocation.gross
        || fills.totals.fee_atoms != allocation.fee
        || fills.totals.all_in_atoms != allocation.all_in
    {
        return Err(Refusal::Binding);
    }
    Ok(Selected { allocation, fills })
}

#[cfg(test)]
mod tests {
    use super::*;
    use maker_interface::canonical::{PriceRegion, MAX_REGIONS};
    use rivalt_v03_core::{risk::Snapshot, Position, SCALE};
    #[test]
    fn reprice_changes_winner_and_unfunded_candidate_cannot_execute() {
        let mut regions = [PriceRegion::default(); MAX_REGIONS];
        regions[0] = PriceRegion {
            end_lots: 1,
            offset: 0,
            slope: 0,
        };
        let shape = LiquidityShape {
            mode: 1,
            ttl_slots: 10,
            skew_step: 1,
            long_cap: 1,
            short_cap: 1,
            bid_count: 1,
            ask_count: 1,
            bids: regions,
            asks: regions,
            ..Default::default()
        };
        let ids = [1, 2, 3].map(|id| Candidate {
            id,
            authority_epoch: 1,
            control_epoch: 1,
            shape_epoch: 1,
            depth_epoch: 1,
        });
        let limits = Limits {
            candidates: ids,
            buy: true,
            quantity: 2,
            all_in: 2030,
            max_fee: 1,
            execution: Execution::Best,
        };
        let rows = [(
            0,
            Position::default(),
            Snapshot {
                price: 1000 * SCALE,
                index: 0,
                initial_bps: 1000,
                maintenance_bps: 500,
            },
        )];
        let user = |id: u8, cash| Participant {
            id: [id; 32],
            cash,
            reserved: 0,
            extra_risk_reservation: 0,
            base_limit: 3,
            legs: &rows,
        };
        let initial = [1000, 1010, 1020];
        let mut books = core::array::from_fn(|i| Book {
            current: ids[i],
            shape: &shape,
            anchor: initial[i],
            consumed: 0,
            live: true,
        });
        let mut makers = [user(1, 1000), user(2, 1000), user(3, 1000)];
        let choose = |books, makers| {
            select(
                0,
                1000,
                &limits,
                user(0, 1000),
                makers,
                books,
                VenueFilters {
                    minimum_gross: 1000,
                    check_oracle_band: true,
                },
            )
        };
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 1, 0]);
        books[2].anchor = 980;
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 0, 1]);
        makers[2].cash = 0;
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 1, 0]);
        books[0].current.id = 4;
        assert!(matches!(choose(books, makers), Err(Refusal::Binding)));
    }
}
