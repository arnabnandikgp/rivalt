use rivalt_v03_core::{funding::*, MAX_LOTS, MAX_ORACLE_PRICE as MAX_PRICE};

fn sample(rate: i128) -> Accumulation {
    Accumulation {
        weighted_rate: 3_600 * rate,
        covered_seconds: 3_600,
    }
}

#[test]
fn exact_epoch_belongs_to_its_own_holders() {
    let delta = epoch_increment(100, sample(RATE_SCALE * 48 / 1000), 3600, 10_000).unwrap();
    assert_eq!((delta.ticks, delta.remainder), (600_000, 0));
    let start = Index { epoch: 0, ticks: 0 };
    let first = start.advance(0, delta).unwrap();
    let second = first.advance(1, delta).unwrap();
    assert!(first.advance(0, delta).is_err());
    let q = 10_000_000;
    assert_eq!(accrued(q, 0, first.ticks).unwrap(), -6_000_000_000_000);
    assert_eq!(
        accrued(q, q * first.ticks, second.ticks).unwrap(),
        -6_000_000_000_000
    );
    assert_eq!(accrued(-q, 0, second.ticks).unwrap(), 12_000_000_000_000);
}

#[test]
fn weighted_covered_duration_cap_scaling_and_negative_residual() {
    let empty = Accumulation {
        weighted_rate: 0,
        covered_seconds: 0,
    };
    let p = impact_premium(100_000, 100_140, 100_340, 200).unwrap();
    assert_eq!(p.rate, 14 * RATE_SCALE / 10_000);
    let n = impact_premium(100_000, 99_650, 99_860, 200).unwrap();
    assert_eq!(n.rate, -p.rate);
    assert_eq!(
        impact_premium(100_000, 99_900, 100_100, 200).unwrap().rate,
        0
    );
    assert!(impact_premium(100_000, 100_200, 100_199, 200).is_err());
    let a = empty
        .segment(p.rate, 50, 30, 60)
        .unwrap()
        .segment(n.rate, 18, 30, 60)
        .unwrap();
    assert_eq!(a.covered_seconds, 48);
    assert_eq!(a.weighted_rate, 12 * p.rate);
    assert!(epoch_increment(
        100_000,
        Accumulation {
            covered_seconds: 47,
            ..a
        },
        60,
        500
    )
    .is_err());
    let capped = epoch_increment(
        100_000,
        Accumulation {
            weighted_rate: RATE_SCALE * 60,
            covered_seconds: 60,
        },
        60,
        2,
    )
    .unwrap();
    assert_eq!(capped.ticks, 333_333);
    assert_eq!(3 * capped.remainder, capped.denominator);
    let small = epoch_increment(1, sample(-1), 3600, 10).unwrap();
    assert_eq!(small.ticks, 0);
    assert!(small.remainder < 0);
    let mut index = Index { epoch: 4, ticks: 7 };
    for epoch in 4..20 {
        index = index.advance(epoch, small).unwrap();
    }
    assert_eq!(index.ticks, 7);
}

#[test]
fn worst_case_products_and_bounds() {
    for sign in [-1, 1] {
        let x = epoch_increment(MAX_PRICE, sample(sign * RATE_SCALE), 3600, 10_000).unwrap();
        assert_eq!(x.ticks, sign * MAX_INDEX / 8);
        assert_eq!(x.remainder, 0);
        assert_eq!(
            accrued(MAX_LOTS, sign * MAX_LOTS * MAX_INDEX, -sign * MAX_INDEX).unwrap(),
            sign * 2 * MAX_LOTS * MAX_INDEX
        );
        assert!(Index {
            ticks: sign * MAX_INDEX,
            epoch: 0
        }
        .advance(0, x)
        .is_err());
    }
    assert!(accrued(MAX_LOTS + 1, 0, 0).is_err());
    assert!(accrued(2, 1, 0).is_err());
    assert!(accrued(0, 1, 0).is_err());
    assert!(impact_premium(i128::MAX, 1, 2, 100).is_err());
    assert!(epoch_increment(
        MAX_PRICE,
        Accumulation {
            weighted_rate: i128::MIN,
            covered_seconds: 3600
        },
        3600,
        10_000
    )
    .is_err());
}

#[test]
fn finalization_uses_covered_seconds_and_preboundary_evidence_exactly_once() {
    let cfg = Schedule {
        seconds: 60,
        max_hold: 10,
        grace: 10,
        boundary_age: 5,
        cap_bps: 100,
    };
    let start = Epoch::empty(100, Index { epoch: 0, ticks: 0 }).unwrap();
    let rate = Premium {
        rate: RATE_SCALE / 1000,
        remainder: 0,
        denominator: 1,
    };
    let mut e = start.sample(cfg, 0, 0, 100, rate).unwrap();
    assert!(e.sample(cfg, 0, 1, 100, rate).is_err());
    assert!(e.sample(cfg, 1, 1, 105, rate).is_err());
    assert!(e.sample(cfg, 0, 0, 105, rate).is_err());
    for t in [110, 120, 138, 148] {
        e = e.sample(cfg, 0, e.sequence, t, rate).unwrap();
    }
    let timely = BoundaryMark {
        price: 48_000,
        published_at: 155,
        accepted_at: 158,
    };
    assert!(e.finalize(cfg, 0, 159, Some(timely)).is_err());
    assert!(e.sample(cfg, 0, e.sequence, 160, rate).is_err());
    let confirmed = e.finalize(cfg, 0, 160, Some(timely)).unwrap();
    assert_eq!(
        (
            confirmed.observed.covered_seconds,
            confirmed.increment.ticks
        ),
        (50, 100_000)
    );
    assert_eq!((confirmed.next.start, confirmed.next.index.epoch), (160, 1));
    assert!(confirmed.next.finalize(cfg, 0, 220, None).is_err());
    for mark in [
        None,
        Some(BoundaryMark {
            accepted_at: 161,
            ..timely
        }),
        Some(BoundaryMark {
            published_at: 154,
            ..timely
        }),
    ] {
        assert!(e.finalize(cfg, 0, 169, mark).is_err());
        assert_eq!(
            e.finalize(cfg, 0, 170, mark).unwrap().outcome,
            Outcome::MissingBoundary
        );
    }
    let empty = confirmed.next.finalize(cfg, 1, 500, None).unwrap();
    assert_eq!(empty.next.start, 220);
    assert_eq!(empty.next.index.ticks, confirmed.next.index.ticks);
    assert_eq!(empty.outcome, Outcome::InsufficientCoverage);
    assert_eq!(empty.next.sequence, 0);
}

#[test]
fn conservative_cohort_envelope_covers_both_price_and_index_extremes() {
    for sign in [-1, 1] {
        let per_lot = 3 * 10_000 * MAX_INDEX;
        let q_limit = i128::MAX / per_lot;
        assert!(aggregate_envelope(sign * q_limit, 0).is_ok());
        assert!(aggregate_envelope(sign * (q_limit + 1), 0).is_err());
        let w_limit = (i128::MAX - q_limit * per_lot) / 10_000;
        assert!(aggregate_envelope(sign * q_limit, sign * w_limit).is_ok());
        assert!(aggregate_envelope(sign * q_limit, sign * (w_limit + 1)).is_err());
    }
    assert!(aggregate_envelope(i128::MIN, 0).is_err());
    assert!(aggregate_envelope(0, i128::MIN).is_err());
}

#[test]
fn two_lot_impact_uses_exact_aggregate_notional() {
    let p = impact_from_gross(100, 2, 201, 220, 1000).unwrap();
    assert_eq!(p.rate, RATE_SCALE / 200);
    assert_eq!(p.remainder, 0);
    let p = impact_from_gross(
        MAX_PRICE,
        MAX_LOTS,
        MAX_PRICE * MAX_LOTS - 2,
        MAX_PRICE * MAX_LOTS - 1,
        1000,
    )
    .unwrap();
    assert_eq!(p.rate, 0);
    assert_eq!(p.remainder, -RATE_SCALE);
    assert_eq!(p.denominator, MAX_PRICE * MAX_LOTS);
}

#[test]
fn reported_routes_both_cover_the_configured_impact_notional() {
    use rivalt_v03_core::PRICE_SUBATOMS_PER_ATOM as SCALE;
    let p = 100 * SCALE;
    let report = |lots, bid, ask| ReportedDepth {
        lots,
        bid_depth: bid,
        ask_depth: ask,
        bid_gross_atoms: 200,
        ask_gross_atoms: 220,
    };
    assert_eq!(impact_lots(150, p).unwrap(), 2);
    assert_eq!(impact_lots(100, p).unwrap(), 1);
    assert_eq!(impact_lots(1, p).unwrap(), 1);
    assert!(impact_lots(0, p).is_err());
    assert!(impact_lots(100_000_001, SCALE).is_err());
    assert_eq!(report(2, 2, 2).premium(150, p, 2000).unwrap().rate, 0);
    assert!(report(1, 2, 2).premium(150, p, 2000).is_err());
    assert!(report(2, 1, 2).premium(150, p, 2000).is_err());
    assert!(report(2, 2, 1).premium(150, p, 2000).is_err());
    assert!(report(2, 2, u64::MAX).premium(150, p, 2000).is_err());
}

#[cfg(feature = "fine-index")]
#[test]
fn epoch_holders_collect_and_withdraw_in_the_fine_account_denomination() {
    use rivalt_v03_core::{
        risk::{portfolio, Snapshot},
        withdrawal, Position, SCALE,
    };
    let delta = epoch_increment(100, sample(RATE_SCALE * 48 / 1000), 3600, 10_000).unwrap();
    let qty = 10_000_000;
    let price = 100 * INDEX_TICKS_PER_SUBATOM;
    let start = Position::default();
    let first = start
        .fill(qty, price, 0)
        .unwrap()
        .fill(-qty, price, delta.ticks)
        .unwrap();
    let second = start.fill(qty, price, delta.ticks).unwrap();
    let contra = start
        .fill(-qty, price, 0)
        .unwrap()
        .realize_funding(2 * delta.ticks)
        .unwrap();
    let mark = Snapshot {
        price,
        index: 2 * delta.ticks,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let end = second.realize_funding(mark.index).unwrap();
    assert_eq!(
        (first.funding, end.funding, contra.funding),
        (-6 * SCALE, -6 * SCALE, 12 * SCALE)
    );
    assert_eq!(
        portfolio(110, 0, &[(1, second, mark)]).unwrap().eligible,
        104 * SCALE
    );
    let withdrawal = withdrawal::plan(110, 0, 4, &[(1, second, mark)]).unwrap();
    let c = &withdrawal.collections[0];
    assert_eq!(
        (c.atoms, c.pool_subatoms, c.dust_subatoms),
        (6, 6 * SCALE, 0)
    );
    assert_eq!(
        (
            c.position.q,
            c.position.basis,
            c.position.checkpoint,
            c.position.funding
        ),
        (qty, second.basis, qty * mark.index, 0)
    );
    assert!(withdrawal::plan(110, 0, 5, &[(1, second, mark)]).is_err());
}
