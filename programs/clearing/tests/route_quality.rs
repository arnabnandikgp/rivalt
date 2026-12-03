//! L17 compares the clearing selector with per-lot enumeration on generated books.
use maker_interface::canonical::{LiquidityShape, PriceRegion, MAX_REGIONS};
use maker_interface::QuoteError;
use rivalt_v03_clearing::selection::{select, Book, Refusal};
use rivalt_v03_core::risk::Snapshot;
use rivalt_v03_core::routing::{Candidate, Execution, Limits, Participant};
use rivalt_v03_core::{Position, SCALE};

fn sample<const N: usize>() {
    let mut evaluated = 0;
    let mut committed = 0;
    let mut infeasible = 0;
    let mut exhausted = 0;
    let mut feasible_refused = 0;
    let mut splits = 0;
    for seed in 0..48u64 {
        let anchors: [u64; N] = core::array::from_fn(|i| 970 + (seed * 19 + i as u64 * 17) % 61);
        let slopes: [u64; N] = core::array::from_fn(|i| (seed + 3 * i as u64) % 9);
        let caps: [u64; N] = core::array::from_fn(|i| 1 + (seed * 7 + i as u64 * 5) % 14);
        let shapes: [LiquidityShape; N] = core::array::from_fn(|i| {
            let mut levels = [PriceRegion::default(); MAX_REGIONS];
            levels[0] = PriceRegion {
                end_lots: 16,
                offset: 0,
                slope: slopes[i],
            };
            LiquidityShape {
                mode: 1,
                ttl_slots: 10,
                skew_step: 1,
                long_cap: 16,
                short_cap: 16,
                bid_count: 1,
                ask_count: 1,
                bids: levels,
                asks: levels,
                ..Default::default()
            }
        });
        let ids: [Candidate; N] = core::array::from_fn(|i| Candidate {
            id: (i + 1) as u32,
            authority_epoch: 1,
            control_epoch: 1,
            shape_epoch: 1,
            depth_epoch: 1,
        });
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
        let trader = Participant {
            id: [0; 32],
            cash: 100_000,
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            restricted_markets: &[],
            base_limit: 16,
            legs: &rows,
        };
        let makers = core::array::from_fn(|i| Participant {
            id: [(i + 1) as u8; 32],
            base_limit: caps[i],
            ..trader
        });
        let books = core::array::from_fn(|i| Book {
            current: ids[i],
            shape: &shapes[i],
            anchor: anchors[i],
            consumed: 0,
            live: true,
        });
        for buy in [false, true] {
            for quantity in [1, 4, 9, 16] {
                let limits = Limits {
                    candidates: ids,
                    buy,
                    quantity,
                    all_in: if buy { 30_000 } else { 1 },
                    max_fee: 8,
                    execution: Execution::Best,
                };
                let mut best: Option<u64> = None;
                // Enumerate singles and each unordered pair once. The financial fixture is flat,
                // overfunded, and fee-covered; only the individual base caps can bind.
                for left in 0..N {
                    for right in left..N {
                        for left_lots in 1..=quantity {
                            let right_lots = quantity - left_lots;
                            if (left == right) != (right_lots == 0) {
                                continue;
                            }
                            evaluated += 1;
                            if left_lots > caps[left] || right_lots > caps[right] {
                                continue;
                            }
                            let mut gross = 0;
                            for (i, qty) in [(left, left_lots), (right, right_lots)] {
                                for step in 0..qty {
                                    gross += if buy {
                                        anchors[i] + step * slopes[i]
                                    } else {
                                        anchors[i] - step * slopes[i]
                                    };
                                }
                            }
                            let fee = (gross * 2u64).div_ceil(10_000);
                            let net = if buy { gross + fee } else { gross - fee };
                            best = Some(match best {
                                Some(b) if buy => b.min(net),
                                Some(b) => b.max(net),
                                None => net,
                            });
                        }
                    }
                }
                match select(0, 200, &limits, trader, makers, books) {
                    Ok(result) => {
                        assert_eq!(
                            Some(result.allocation.all_in),
                            best,
                            "width={N} seed={seed} buy={buy} lots={quantity}"
                        );
                        let exact = core::array::from_fn(|i| result.allocation.lots[i]);
                        let explicit = Limits {
                            execution: Execution::Explicit(exact),
                            ..limits
                        };
                        let replay = select(0, 200, &explicit, trader, makers, books).unwrap();
                        assert_eq!(replay.allocation, result.allocation);
                        splits += usize::from(exact.iter().filter(|q| **q > 0).count() == 2);
                        committed += 1;
                    }
                    Err(Refusal::NoFill) => {
                        assert_eq!(best, None);
                        infeasible += 1;
                    }
                    Err(Refusal::Quote(QuoteError::SearchLimit)) => {
                        exhausted += 1;
                        feasible_refused += usize::from(best.is_some());
                    }
                    Err(err) => panic!("width={N} seed={seed}: {err:?}"),
                }
            }
        }
    }
    assert!(committed > 0 && splits > 0 && feasible_refused > 0);
    assert_eq!(committed + infeasible + exhausted, 384);
    println!("L17 width={N} cases=384 allocations={evaluated} fills={committed} splits={splits} infeasible={infeasible} search_limit={exhausted} feasible_refused={feasible_refused}");
}

#[test]
fn bounded_selector_matches_exhaustive_two_leg_economics() {
    sample::<2>();
    sample::<3>();
}
