//! Execution-time economic selection over account snapshots validated by clearing.
use maker_interface::{
    canonical::{ExecutionCurve, LiquidityShape},
    routing::{select_for_clearing, Allocation, Order},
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

pub struct Selected<const N: usize = 3> {
    pub allocation: Allocation,
    pub fills: Fills<N>,
}

/// An unavailable quote may lose to another candidate. Integrity errors in
/// structural account identity, economic state or portfolio coverage abort the request.
pub fn select<const N: usize>(
    market: u32,
    maker_stress_bps: u16,
    limits: &Limits<N>,
    trader: Participant<'_>,
    makers: [Participant<'_>; N],
    books: [Book<'_>; N],
) -> Result<Selected<N>, Refusal> {
    select_chunk(
        market,
        maker_stress_bps,
        limits,
        trader,
        makers,
        books,
        None,
    )
}

#[inline(never)]
pub(crate) fn select_chunk<const N: usize>(
    market: u32,
    maker_stress_bps: u16,
    limits: &Limits<N>,
    trader: Participant<'_>,
    makers: [Participant<'_>; N],
    books: [Book<'_>; N],
    chunk: Option<rivalt_v03_core::intents::Chunk>,
) -> Result<Selected<N>, Refusal> {
    let side = u8::from(!limits.buy);
    if !(1..=3).contains(&N) {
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
            curves[i] = Some(ExecutionCurve::new_with_ttl(
                book.shape,
                book.anchor,
                side,
                i64::try_from(inventory.q).map_err(|_| Refusal::Binding)?,
                book.consumed,
                800,
            )?);
        }
    }
    #[cfg(feature = "local-unified")]
    if N > 1 && chunk.is_none() && matches!(limits.execution, Execution::Best) {
        return cached_best(
            market,
            maker_stress_bps,
            limits,
            trader,
            makers,
            books,
            curves,
        );
    }
    let evaluate = |lots: [u64; 3], amounts: [u64; 3]| {
        let quotes = core::array::from_fn(|i| Quote {
            candidate: books[i].current,
            live: books[i].live,
            lots: lots[i],
            gross_atoms: amounts[i],
        });
        let mut funded = trader;
        if let Some(chunk) = chunk {
            let totals = limits.check(quotes)?;
            funded.reserved = chunk
                .settlement(totals.gross_atoms, totals.fee_atoms, trader.reserved)?
                .1;
        }
        plan_route(market, maker_stress_bps, limits, quotes, funded, makers)
    };
    if let Execution::Explicit(exact) = limits.execution {
        // Explicit orders reprice these exact legs under the same signed economic limits.
        let mut lots = [0; 3];
        let mut amounts = [0; 3];
        for (i, quantity) in exact.into_iter().enumerate() {
            if quantity > 0 {
                let curve = curves[i].ok_or(Refusal::NoFill)?;
                lots[i] = quantity;
                amounts[i] = curve.quote(quantity)?.0;
            }
        }
        let fills = evaluate(lots, amounts).map_err(Refusal::Finance)?;
        let allocation = Allocation {
            lots,
            amounts,
            gross: fills.totals.gross_atoms,
            fee: fills.totals.fee_atoms,
            all_in: fills.totals.all_in_atoms,
        };
        return Ok(Selected { allocation, fills });
    }
    let order = Order {
        side,
        lots: limits.quantity,
        all_in_limit: limits.all_in,
        max_fee: limits.max_fee,
    };
    let mut winning = None;
    let allocation = select_for_clearing(order, curves, |a| match evaluate(a.lots, a.amounts) {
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
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            restricted_markets: &[],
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
        let choose = |books, makers| select(0, 0, &limits, user(0, 1000), makers, books);
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 1, 0]);
        books[2].anchor = 980;
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 0, 1]);
        makers[2].cash = 0;
        assert_eq!(choose(books, makers).unwrap().allocation.lots, [1, 1, 0]);
        books[0].current.id = 4;
        assert!(matches!(choose(books, makers), Err(Refusal::Binding)));
    }

    #[test]
    fn maximum_position_reverses_across_two_independently_bounded_books() {
        let max = rivalt_v03_core::MAX_LOTS as u64;
        let mut levels = [PriceRegion::default(); MAX_REGIONS];
        levels[0] = PriceRegion {
            end_lots: max,
            offset: 0,
            slope: 0,
        };
        let shape = LiquidityShape {
            mode: 1,
            ttl_slots: 800,
            skew_step: 1,
            long_cap: max,
            short_cap: max,
            bid_count: 1,
            ask_count: 1,
            bids: levels,
            asks: levels,
            ..Default::default()
        };
        let snap = Snapshot {
            price: SCALE,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let existing = [(
            0,
            Position::default()
                .fill(-i128::from(max), SCALE, 0)
                .unwrap(),
            snap,
        )];
        let blank = [(0, Position::default(), snap)];
        let trader = Participant {
            id: [9; 32],
            cash: max,
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            restricted_markets: &[],
            base_limit: max,
            legs: &existing,
        };
        let candidates = [1u32, 2].map(|id| Candidate {
            id,
            authority_epoch: 1,
            control_epoch: 1,
            shape_epoch: 1,
            depth_epoch: 1,
        });
        let makers = [1, 2].map(|i| Participant {
            id: [i; 32],
            legs: &blank,
            ..trader
        });
        let books = candidates.map(|current| Book {
            current,
            shape: &shape,
            anchor: 1,
            consumed: 0,
            live: true,
        });
        let mut order = Limits {
            candidates,
            buy: true,
            quantity: 2 * max,
            all_in: 2 * max + 40_000,
            max_fee: 40_000,
            execution: Execution::Best,
        };
        let best = select(0, 200, &order, trader, makers, books).unwrap();
        assert_eq!(best.allocation.lots, [max, max, 0]);
        assert_eq!(best.fills.trader.position.q, i128::from(max));
        order.execution = Execution::Explicit([max, max]);
        assert_eq!(
            select(0, 200, &order, trader, makers, books)
                .unwrap()
                .allocation,
            best.allocation
        );
    }

    #[test]
    fn positive_sale_inside_signed_limits_uses_current_margin_mark() {
        for (mark, bid) in [(100u64, 89u64), (1000, 999)] {
            let mut levels = [PriceRegion::default(); MAX_REGIONS];
            levels[0] = PriceRegion {
                end_lots: 2,
                offset: 0,
                slope: 0,
            };
            let shape = LiquidityShape {
                mode: 1,
                ttl_slots: 800,
                skew_step: 1,
                long_cap: 2,
                short_cap: 2,
                bid_count: 1,
                ask_count: 1,
                bids: levels,
                asks: levels,
                ..Default::default()
            };
            let ids = [1, 2, 3].map(|id| Candidate {
                id,
                authority_epoch: 1,
                control_epoch: 1,
                shape_epoch: 1,
                depth_epoch: 1,
            });
            let snap = Snapshot {
                price: i128::from(mark) * SCALE,
                index: 0,
                initial_bps: 1000,
                maintenance_bps: 500,
            };
            let old = [(0, Position::default().fill(1, snap.price, 0).unwrap(), snap)];
            let blank = [(0, Position::default(), snap)];
            let trader = Participant {
                id: [9; 32],
                cash: 1000,
                funded_fraction: 0,
                reserved: 0,
                extra_risk_reservation: 0,
                restricted_markets: &[],
                base_limit: 2,
                legs: &old,
            };
            let makers = [1, 2, 3].map(|id| Participant {
                id: [id; 32],
                legs: &blank,
                ..trader
            });
            let books = core::array::from_fn(|i| Book {
                current: ids[i],
                shape: &shape,
                anchor: bid,
                consumed: 0,
                live: i == 0,
            });
            let mut order = Limits {
                candidates: ids,
                buy: false,
                quantity: 1,
                all_in: bid - 1,
                max_fee: 1,
                execution: Execution::Best,
            };
            let chosen = select(0, 0, &order, trader, makers, books).unwrap();
            assert_eq!(chosen.fills.trader.position.q, 0);
            assert_eq!(
                chosen.fills.trader.position.trading,
                (i128::from(bid) - i128::from(mark)) * SCALE
            );
            assert_eq!(chosen.fills.totals.all_in_atoms, bid - 1);
            let quotes = core::array::from_fn(|i| Quote {
                candidate: ids[i],
                live: i == 0,
                lots: u64::from(i == 0),
                gross_atoms: if i == 0 { bid } else { 0 },
            });
            let narrow = Limits {
                candidates: [ids[0]],
                buy: order.buy,
                quantity: order.quantity,
                all_in: order.all_in,
                max_fee: order.max_fee,
                execution: Execution::Best,
            };
            assert_eq!(
                select(0, 0, &narrow, trader, [makers[0]], [books[0]])
                    .unwrap()
                    .allocation,
                chosen.allocation
            );
            order.execution = Execution::Explicit([1, 0, 0]);
            assert_eq!(
                select(0, 0, &order, trader, makers, books)
                    .unwrap()
                    .allocation,
                chosen.allocation
            );
            assert_eq!(
                plan_route(0, 0, &order, quotes, trader, makers)
                    .unwrap()
                    .trader,
                chosen.fills.trader
            );
            order.all_in = bid;
            assert!(plan_route(0, 0, &order, quotes, trader, makers).is_err());
            order.execution = Execution::Best;
            assert!(matches!(
                select(0, 0, &order, trader, makers, books),
                Err(Refusal::NoFill)
            ));
        }
    }
}

#[cfg(feature = "local-unified")]
/// Keep the registered-book search order, work budget and refusal behavior.
#[inline(never)]
fn cached_best<const N: usize>(
    market: u32,
    stress: u16,
    limits: &Limits<N>,
    trader: Participant<'_>,
    makers: [Participant<'_>; N],
    books: [Book<'_>; N],
    curves: [Option<ExecutionCurve<'_>>; 3],
) -> Result<Selected<N>, Refusal> {
    let side = u8::from(!limits.buy);
    let order = Order {
        side,
        lots: limits.quantity,
        all_in_limit: limits.all_in,
        max_fee: limits.max_fee,
    };
    let mut cache =
        rivalt_v03_core::admission::Evaluator::new(market, stress, *limits, trader, makers);
    let quotes = |allocation: &Allocation| {
        core::array::from_fn(|i| Quote {
            candidate: books[i].current,
            live: books[i].live,
            lots: allocation.lots[i],
            gross_atoms: allocation.amounts[i],
        })
    };
    let allocation = select_for_clearing(order, curves, |a| match cache.check(quotes(a)) {
        Ok(_) => Ok(true),
        Err(Finance::Minimum | Finance::Debt | Finance::Bounds) => Ok(false),
        Err(e) => Err(Refusal::Finance(e)),
    })?
    .ok_or(Refusal::NoFill)?;
    let fills = cache
        .winner(quotes(&allocation))
        .map_err(Refusal::Finance)?;
    if (allocation.gross, allocation.fee, allocation.all_in)
        != (
            fills.totals.gross_atoms,
            fills.totals.fee_atoms,
            fills.totals.all_in_atoms,
        )
    {
        return Err(Refusal::Binding);
    }
    Ok(Selected { allocation, fills })
}
