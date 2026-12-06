//! Rank every authorized allocation on live authenticated publications before selecting its pages.
use super::*;
use maker_interface::{canonical::ExecutionCurve, routing::Allocation, QuoteError};
use rivalt_v03_core::{admission::Evaluator, routing::Quote};

#[inline(never)]
pub(super) fn select<const N: usize>(
    a: &mut Accounts,
    c: &ExecuteMarket,
    intent: &RouteIntent,
    now: Publication,
    trader: &Trader,
    nominees: &[Box<Nominee>],
    menu: &AllocationMenu,
    sources: &mut [ExecutionSource],
) -> Result<Box<selection::Selected<N>>> {
    let limits = Limits {
        candidates: core::array::from_fn(|i| intent.candidates[i].epochs()),
        buy: intent.buy,
        quantity: intent.quantity,
        all_in: intent.all_in,
        max_fee: intent.max_fee,
        execution: Execution::Best,
    };
    let restricted = if c.risk.settlement_status != 0 {
        core::slice::from_ref(&c.market.id)
    } else {
        &[]
    };
    let mut eval = Box::new(Evaluator::<N>::new(
        c.market.id,
        c.budget.maker_stress_bps,
        limits,
        trader.participant(c.record.financial),
        core::array::from_fn(|i| nominees[i].participant(restricted)),
    ));
    let domains = eval.verified_domains().ok_or(Fault::IncompletePortfolio)?;
    let mut points: Vec<Vec<(u64, u64)>> = Vec::with_capacity(N);
    for (i, m) in nominees.iter().enumerate() {
        let offer = m.offer(now, intent.buy);
        require!(
            offer.current == intent.candidates[i].epochs(),
            Fault::MakerBinding
        );
        let mut sizes = Vec::new();
        for vector in &menu.vectors {
            let q = vector[i];
            if q > 0 && domains[i].is_some_and(|(l, h)| l <= q && q <= h) && !sizes.contains(&q) {
                sizes.push(q);
            }
        }
        sizes.sort_unstable();
        let mut table = Vec::new();
        if menu.generations[i] == 0 {
            if offer.live {
                let curve = ExecutionCurve::new_with_ttl(
                    offer.shape,
                    offer.anchor,
                    u8::from(!intent.buy),
                    m.position.core.q,
                    offer.consumed,
                    800,
                )
                .map_err(|_| Fault::MakerBinding)?;
                for q in sizes {
                    match curve.quote(q) {
                        Ok((gross, _)) => table.push((q, gross)),
                        Err(QuoteError::Capacity) => {}
                        Err(_) => return Err(Fault::MakerBinding.into()),
                    }
                }
            }
        } else {
            let (address, bump) =
                find_program_address(&[b"firm", a.views[m.lane_idx].address().as_ref()], &ID);
            let id = a.lookup(address, false, Fault::MakerBinding)?;
            let term: BindingPublication = a.read(id)?;
            require!(
                term.bump == bump
                    && term.version == VERSION
                    && term.lane == *a.views[m.lane_idx].address()
                    && term.owner == m.registration.owner
                    && term.generation == menu.generations[i]
                    && term.depth_epoch == m.lane.depth_epoch
                    && term.active,
                Fault::MakerBinding
            );
            sources[i] = ExecutionSource {
                maker: m.registration.id,
                lane: m.lane.position,
                publication: address,
                family: term.terms.family,
                generation: term.generation,
                sequence: term.sequence,
            };
            let published = Publication {
                slot: term.slot,
                time: term.time,
            };
            if m.registration.active == 1
                && m.lane.active == 1
                && m.position.closed == 0
                && now.slot < term.expiry_slot
                && now.time < term.expiry_time
                && published.live(now, term.terms.ttl_slots.into(), 120)
            {
                for lots in sizes {
                    match term.terms.quote(
                        term.anchor,
                        intent.buy,
                        m.position.core.q,
                        offer.consumed,
                        lots,
                    ) {
                        Ok(gross) => table.push((lots, gross)),
                        Err(QuoteError::Capacity) => {}
                        Err(_) => return Err(Fault::MakerBinding.into()),
                    }
                }
            }
        }
        points.push(table);
    }
    let mut best: Option<(Allocation, [Quote; N])> = None;
    for &v in &menu.vectors {
        let mut amounts = [0; 3];
        let mut available = true;
        for i in 0..N {
            if v[i] != 0 {
                if let Some((_, gross)) = points[i].iter().find(|(q, _)| *q == v[i]) {
                    amounts[i] = *gross;
                } else {
                    available = false;
                    break;
                }
            }
        }
        if !available {
            continue;
        }
        let quotes = core::array::from_fn(|i| Quote {
            candidate: intent.candidates[i].epochs(),
            live: true,
            lots: v[i],
            gross_atoms: amounts[i],
        });
        match eval.check(quotes) {
            Ok(t) => {
                if (intent.buy && t.gross_atoms > menu.gross_limit)
                    || (!intent.buy && t.gross_atoms < menu.gross_limit)
                {
                    continue;
                }
                let route = Allocation {
                    lots: v,
                    amounts,
                    gross: t.gross_atoms,
                    fee: t.fee_atoms,
                    all_in: t.all_in_atoms,
                };
                if best
                    .as_ref()
                    .is_none_or(|(old, _)| route.better(*old, u8::from(!intent.buy)))
                {
                    best = Some((route, quotes));
                }
            }
            Err(
                rivalt_v03_core::Error::Minimum
                | rivalt_v03_core::Error::Debt
                | rivalt_v03_core::Error::Bounds,
            ) => {}
            Err(_) => return Err(Fault::MakerBinding.into()),
        }
    }
    let (allocation, quotes) = best.ok_or(Fault::QuoteUnavailable)?;
    let fills = eval.winner(quotes).map_err(|_| Fault::MakerBinding)?;
    require!(
        fills.totals.gross_atoms == allocation.gross
            && fills.totals.fee_atoms == allocation.fee
            && fills.totals.all_in_atoms == allocation.all_in,
        Fault::MakerBinding
    );
    Ok(Box::new(selection::Selected { allocation, fills }))
}
