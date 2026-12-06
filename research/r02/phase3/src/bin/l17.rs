//! Replay the release cap workload. Print one compact record per order for an independent tie oracle.
use r02_admission::{
    benchmark::{better, candidate, conserve},
    domain, Evaluator,
};
use rivalt_v03_core::{
    risk::Snapshot,
    routing::{plan_route, Execution, Limits, Participant, Quote},
    Error, Position, SCALE,
};

fn sweep<const N: usize>() {
    for seed in 0..48u64 {
        for buy in [false, true] {
            for quantity in [1, 4, 9, 16] {
                let s = Snapshot {
                    price: 1000 * SCALE,
                    index: 0,
                    initial_bps: 1000,
                    maintenance_bps: 500,
                };
                let rows = [(0, Position::default(), s)];
                let p = Participant {
                    id: [0; 32],
                    cash: 100000,
                    funded_fraction: 0,
                    reserved: 0,
                    extra_risk_reservation: 0,
                    base_limit: 16,
                    restricted_markets: &[],
                    legs: &rows,
                };
                let makers = core::array::from_fn(|i| Participant {
                    id: [(i + 1) as u8; 32],
                    base_limit: 1 + (seed * 7 + i as u64 * 5) % 14,
                    ..p
                });
                let limits = Limits {
                    candidates: core::array::from_fn(|i| candidate(i as u32 + 1)),
                    buy,
                    quantity,
                    all_in: if buy { 30000 } else { 1 },
                    max_fee: 8,
                    execution: Execution::Best,
                };
                let mut fast = Evaluator::new(0, 200, limits, p, makers);
                let domains = fast.verified_domains().expect("validated fixture");
                let price = |lots: [u64; N]| {
                    core::array::from_fn(|i| {
                        let q = lots[i];
                        let a = 970 + (seed * 19 + i as u64 * 17) % 61;
                        let slope = (seed + 3 * i as u64) % 9;
                        let impact = slope * q * q.saturating_sub(1) / 2;
                        Quote {
                            candidate: limits.candidates[i],
                            live: true,
                            lots: q,
                            gross_atoms: if buy { q * a + impact } else { q * a - impact },
                        }
                    })
                };
                let mut direct = None;
                let mut visited = 0;
                let mut outside = 0;
                domain::allocations(quantity, [Some((1, quantity)); N], |lots| {
                    visited += 1;
                    let quotes = price(lots);
                    let original = plan_route(0, 200, &limits, quotes, p, makers);
                    let included = lots.into_iter().enumerate().all(|(i, z)| {
                        z == 0 || domains[i].is_some_and(|(l, h)| (l..=h).contains(&z))
                    });
                    assert_eq!(original.is_ok(), included, "flat overfunded fixture");
                    outside += u32::from(!included);
                    let check = fast.check(quotes);
                    assert_eq!(check, original.as_ref().map(|f| f.totals).map_err(|e| *e));
                    if let Ok(f) = original {
                        conserve(p, makers, &f, 0).unwrap();
                        if direct
                            .is_none_or(|(old, n)| better(buy, f.totals.all_in_atoms, lots, n, old))
                        {
                            direct = Some((lots, f.totals.all_in_atoms));
                        }
                    }
                });
                let mut measured = Evaluator::new(0, 200, limits, p, makers);
                let mut best = None;
                let mut priced = 0;
                domain::allocations(quantity, domains, |lots| {
                    priced += 1;
                    let q = price(lots);
                    match measured.check(q) {
                        Ok(t) => {
                            if best.is_none_or(|(old, n)| better(buy, t.all_in_atoms, lots, n, old))
                            {
                                best = Some((lots, t.all_in_atoms))
                            }
                        }
                        Err(Error::Minimum | Error::Bounds | Error::Debt) => {}
                        Err(e) => panic!("{e:?}"),
                    }
                });
                assert_eq!(visited - priced, outside);
                assert_eq!(direct, best);
                let (q, n) = best.unwrap_or(([0; N], 0));
                if best.is_some() {
                    let f = measured.winner(price(q)).unwrap();
                    conserve(p, makers, &f, 0).unwrap();
                    assert_eq!(n, f.totals.all_in_atoms);
                }
                println!(
                    "{} {} {} {} {} {} {} {} {} {} {} {} {} {}",
                    N,
                    seed,
                    u8::from(buy),
                    quantity,
                    n,
                    q[0],
                    q[1],
                    q.get(2).unwrap_or(&0),
                    visited,
                    priced,
                    measured.counts.maker_evaluations,
                    measured.counts.maker_hits,
                    measured.counts.trader_evaluations,
                    measured.counts.trader_hits
                );
            }
        }
    }
}
fn main() {
    sweep::<2>();
    sweep::<3>();
}
