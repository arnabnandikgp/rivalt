use rivalt_v03_core::risk::{classify_interval, Breach, Contribution, Snapshot};
use rivalt_v03_core::{BPS, PRICE_QUANTUM};

#[test]
fn classifies_both_sides_against_exhaustive_rational_members() {
    // Half-open buckets with quarter-tick member keys include the lower endpoint.
    // Direct maintenance checks use signed base and book value atomically at each mark.
    for q in [-4_i128, 4] {
        for lower in -3..=3 {
            let upper = lower + 2;
            for oracle in 1..=4 {
                for funding in -3..=6 {
                    for rate in [0, 1250, 2500, 5000] {
                        let snap = Snapshot {
                            price: oracle * PRICE_QUANTUM,
                            index: funding * PRICE_QUANTUM,
                            maintenance_bps: rate,
                            initial_bps: 5000,
                        };
                        let class = classify_interval(
                            q > 0,
                            lower * PRICE_QUANTUM,
                            upper * PRICE_QUANTUM,
                            snap,
                        )
                        .unwrap();
                        let mut healthy = 0;
                        for offset in 0..8 {
                            let w = q.signum() * (4 * lower + offset) * PRICE_QUANTUM;
                            let h = (q * (snap.price - snap.index) - w) * BPS
                                - q.abs() * snap.price * rate;
                            healthy += usize::from(h > 0);
                            assert_eq!(
                                Contribution { q, w, cash: 0 }.surplus_bps(snap).unwrap(),
                                h
                            );
                        }
                        match class {
                            Breach::Safe => assert_eq!(healthy, 8),
                            Breach::Full => assert_eq!(healthy, 0),
                            Breach::Boundary => {}
                        }
                        let x = (BPS - q.signum() * rate) * snap.price - BPS * snap.index;
                        let a = lower * PRICE_QUANTUM * BPS;
                        let b = upper * PRICE_QUANTUM * BPS;
                        let expected = if q > 0 && x >= b || q < 0 && x < a {
                            Breach::Safe
                        } else if q > 0 && x <= a || q < 0 && x >= b {
                            Breach::Full
                        } else {
                            Breach::Boundary
                        };
                        assert_eq!(class, expected);
                    }
                }
            }
        }
    }
}

#[test]
fn r05_marks_classify_only_the_exact_boundary_members() {
    let p = PRICE_QUANTUM;
    let snap = Snapshot {
        price: 94_755 * p,
        index: 0,
        maintenance_bps: 0,
        initial_bps: 1000,
    };
    for q in [-1, 1] {
        assert_eq!(
            classify_interval(q > 0, 94_700 * p, 94_800 * p, snap).unwrap(),
            Breach::Boundary
        );
        let eligible = [94_720, 94_750, 94_790].map(|key| {
            Contribution {
                q,
                w: q * key * p,
                cash: 0,
            }
            .surplus_bps(snap)
            .unwrap()
                <= 0
        });
        assert_eq!(
            eligible,
            if q > 0 {
                [false, false, true]
            } else {
                [true, true, false]
            }
        );
        for (price, long, short) in [
            (94_700, Breach::Full, Breach::Boundary),
            (94_800, Breach::Safe, Breach::Full),
        ] {
            let mark = Snapshot {
                price: price * p,
                ..snap
            };
            assert_eq!(
                classify_interval(q > 0, 94_700 * p, 94_800 * p, mark).unwrap(),
                if q > 0 { long } else { short }
            );
        }
    }
    assert_eq!(
        classify_interval(true, i128::MIN, i128::MAX, snap).unwrap(),
        Breach::Boundary
    );
    assert!(classify_interval(true, 0, 0, snap).is_err());
}

#[test]
fn r07_settled_cash_updates_the_only_member_without_a_new_generation() {
    use rivalt_v03_core::{
        cohort::{Cohort, MemberChange},
        settlement::collect,
        Position, SCALE,
    };
    let ip = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let old = Contribution::isolated(ip, 30).unwrap();
    let transfer = collect(ip, 95 * SCALE, 2 * SCALE, 30, 0, 0).unwrap();
    assert_eq!(transfer.cash, 23);
    let after = Contribution::isolated(transfer.position, transfer.cash).unwrap();
    assert_eq!((after.q, after.w), (old.q, old.w));
    assert_eq!(old.tick(SCALE).unwrap(), after.tick(SCALE).unwrap());
    let cell = Cohort::default().insert(old, 10).unwrap();
    let result = cell
        .apply(
            &[MemberChange {
                before: Some((old, cell.generation)),
                after: Some(after),
            }],
            10,
        )
        .unwrap();
    assert_eq!(result, Cohort { cash: 23, ..cell });
    // A retained member can update even at the highest generation. A truly new generation must refuse overflow.
    let last = Cohort {
        generation: u64::MAX,
        ..cell
    };
    assert_eq!(
        last.apply(
            &[MemberChange {
                before: Some((old, u64::MAX)),
                after: Some(after)
            }],
            10
        )
        .unwrap()
        .generation,
        u64::MAX
    );
    let retired = last.remove(old, u64::MAX).unwrap();
    assert!(retired.insert(after, 10).is_err());
}

#[test]
fn same_cell_batch_preserves_incumbents_and_fences_complete_replacement() {
    use rivalt_v03_core::cohort::{Cohort, Error, MemberChange};
    let a = Contribution {
        q: 2,
        w: -7,
        cash: 15,
    };
    let b = Contribution {
        q: 3,
        w: 11,
        cash: 9,
    };
    let old = Cohort::default()
        .insert(a, 5)
        .unwrap()
        .insert(b, 5)
        .unwrap();
    let a_new = Contribution {
        q: 4,
        w: 31,
        cash: 12,
    };
    let b_new = Contribution {
        q: 1,
        w: -21,
        cash: 8,
    };
    let changes = [
        MemberChange {
            before: Some((a, 1)),
            after: Some(a_new),
        },
        MemberChange {
            before: Some((b, 1)),
            after: Some(b_new),
        },
    ];
    let post = old.apply(&changes, 5).unwrap();
    assert_eq!(
        (post.q, post.w, post.cash, post.members, post.generation),
        (5, 10, 20, 2, 1)
    );
    assert_eq!(old.apply(&[changes[1], changes[0]], 5).unwrap(), post);
    assert_eq!(old.apply(&changes, 4), Err(Error::BaseCapacity));
    assert_eq!(
        old.apply(
            &[MemberChange {
                before: Some((a, 2)),
                after: Some(a_new)
            }],
            5
        ),
        Err(Error::Membership)
    );
    let successor = old
        .apply(
            &[
                MemberChange {
                    before: Some((a, 1)),
                    after: None,
                },
                MemberChange {
                    before: Some((b, 1)),
                    after: None,
                },
                MemberChange {
                    before: None,
                    after: Some(a_new),
                },
            ],
            5,
        )
        .unwrap();
    assert_eq!(
        (successor.members, successor.q, successor.generation),
        (1, 4, 2)
    );
    assert_eq!(successor.remove(a_new, 1), Err(Error::Membership));
}
