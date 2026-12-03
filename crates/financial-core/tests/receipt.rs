use rivalt_v03_core::{
    cohort::FundedCohort,
    receipt::{Bounds, Receipt},
    risk::Snapshot,
    SCALE as S,
};
fn snap(price: i128) -> Snapshot {
    Snapshot {
        price: price * S,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
fn cell(q: i128, w: i128, cash: i128) -> FundedCohort {
    FundedCohort {
        members: 2,
        generation: 1,
        q,
        w: w * S,
        cash: (cash * S) as u128,
    }
}
#[test]
fn mixed_receipt_tracks_signed_equity_and_disjoint_refund_with_both_orders() {
    // At P=2005 and F=0, 4 lots have key 1980, 21 lots have key 2005+100/21.
    let (receipt, commit) = Receipt::commit(
        cell(25, 25 * 2005, 200),
        1980 * S,
        2010 * S,
        snap(2005),
        0,
        125,
    )
    .unwrap();
    let r = receipt.reserves();
    assert_eq!(
        (
            r.draw_atoms,
            r.claim_units,
            r.refund_units,
            r.available_units
        ),
        (125, 125 * S, 125 * S, 75 * S)
    );
    assert_eq!(
        (commit.claims, commit.resources, commit.adjustment),
        (200 * S, 325 * S, 125 * S)
    );
    assert!(receipt.finalize(0).is_err());
    for order in [[100 * S, -100 * S], [-100 * S, 100 * S]] {
        let mut active = receipt;
        for e in order {
            let (next, delta) = active.materialize(e).unwrap();
            active = next;
            assert_eq!(
                (delta.claims, delta.resources, delta.adjustment),
                (-e, -e.max(0), e.min(0))
            );
        }
        assert!(active.materialize(0).is_err());
        let end = active.finalize(0).unwrap();
        assert_eq!(
            (
                end.refund_atoms,
                end.source_units,
                r.available_units + end.release_units
            ),
            (25, 0, 200 * S)
        );
        assert_eq!(
            (
                end.journal.claims,
                end.journal.resources,
                end.journal.adjustment
            ),
            (0, -25 * S, -25 * S)
        );
    }
    assert!(Receipt::commit(
        cell(25, 25 * 2005, 124),
        1980 * S,
        2010 * S,
        snap(2005),
        0,
        125
    )
    .is_err());
    assert!(Receipt::commit(
        cell(25, 25 * 2005, 200),
        1980 * S,
        2010 * S,
        snap(2005),
        0,
        124
    )
    .is_err());
    assert!(receipt.materialize(-126 * S).is_err());
    let (one, _) = receipt.materialize(100 * S).unwrap();
    assert!(one.materialize(-99 * S).is_err());
    assert_eq!(receipt.resume(one.progress()).unwrap(), one);
    let mut corrupt = one.progress();
    corrupt.signed_remaining = 0;
    assert!(receipt.resume(corrupt).is_err());
    corrupt = one.progress();
    corrupt.members_left = 2;
    assert!(receipt.resume(corrupt).is_err());
}

#[test]
fn one_sign_exact_bounds_and_both_sides_of_a_rebound() {
    for (q, w) in [(50, 50 * 90_012), (-50, -50 * 90_012)] {
        let a = 90_000 * S;
        let b = 90_025 * S;
        for price in [89_990, 90_010, 90_030] {
            let bounds = Bounds::from_interval(q, w * S, a, b, snap(price)).unwrap();
            let e = q * (price - 90_012) * S;
            assert_eq!(bounds.equity, e);
            if price == 90_010 {
                assert!(!bounds.exact_deficit);
            } else {
                assert!(bounds.exact_deficit);
                assert_eq!((bounds.claims, bounds.deficit), (e.max(0), (-e).max(0)));
            }
        }
        assert!(Bounds::from_interval(q, q * b, a, b, snap(90_010)).is_err());
    }
    assert!(
        Bounds::from_interval(50, 50 * 90_012 * S, 90_000 * S, 90_025 * S, snap(100_000)).is_err()
    );
    assert!(
        Bounds::from_interval(-50, -50 * 90_012 * S, 90_000 * S, 90_025 * S, snap(80_000)).is_err()
    );
}

#[test]
fn fractional_exact_deficit_refunds_only_the_originating_insurance_source() {
    let c = FundedCohort {
        members: 1,
        generation: 1,
        q: 1,
        w: 101 * S + S * 4 / 10,
        cash: S as u128,
    };
    let (receipt, _) = Receipt::commit(c, 101 * S, 102 * S, snap(101), 0, 1).unwrap();
    let (receipt, _) = receipt.materialize(-4 * S / 10).unwrap();
    let end = receipt.finalize(6 * S / 10).unwrap();
    assert_eq!(
        (end.refund_atoms, end.source_units, end.release_units),
        (1, 2 * S / 10, 0)
    );
}

#[test]
fn member_uses_the_frozen_price_funding_and_complete_generation_identity() {
    use rivalt_v03_core::{
        default::{MarketPolicy, SettlementStatus},
        receipt::{Closure, FrozenMember, Generation},
        takeover::Receiver,
        Position,
    };
    let origin = Generation {
        market: 11,
        custody_shard: 0,
        risk_shard: 4,
        short: false,
        page: 1,
        offset: 2,
        incarnation: 1,
        generation: 5,
    };
    let policy = MarketPolicy {
        market: 11,
        status: SettlementStatus::Normal,
        epoch: 3,
        revision: 12,
    };
    let mut tick = cell(25, 25 * 2005, 200);
    tick.generation = 5;
    let receiver = Receiver {
        position: Position {
            q: -2,
            basis: -4020 * S,
            trading: -3 * S,
            ..Position::default()
        },
        committed_cash: 6000,
        reserved_cash: 0,
        max_base: 25,
        reserved_base: 0,
        stress_atoms: 10,
    };
    let plan = |policy, r| Closure::plan(origin, 30 * S, tick, snap(2005), policy, r, 0, 0, 125);
    assert!(plan(
        MarketPolicy {
            status: SettlementStatus::Pending,
            ..policy
        },
        receiver
    )
    .is_err());
    assert!(plan(
        policy,
        Receiver {
            max_base: 22,
            ..receiver
        }
    )
    .is_err());
    let (mut closure, _) = plan(policy, receiver).unwrap();
    assert_eq!(closure.receiver_after.q, 23);
    assert_eq!(closure.receiver_after.trading, 7 * S);
    let m1 = FrozenMember {
        origin,
        position: Position {
            q: 4,
            basis: 4 * 2005 * S,
            ..Position::default()
        },
        funded_units: 100 * S,
        reserved_atoms: 0,
    };
    for wrong in [
        Generation {
            market: 12,
            ..origin
        },
        Generation {
            custody_shard: 1,
            ..origin
        },
        Generation {
            risk_shard: 3,
            ..origin
        },
        Generation {
            generation: 6,
            ..origin
        },
        Generation {
            incarnation: 2,
            ..origin
        },
        Generation { page: 2, ..origin },
        Generation {
            offset: 3,
            ..origin
        },
    ] {
        let mut marker = Some(FrozenMember {
            origin: wrong,
            ..m1
        });
        let before = (closure, marker);
        assert!(closure.materialize(&mut marker).is_err());
        assert_eq!((closure, marker), before);
    }
    let mut reserved = Some(FrozenMember {
        reserved_atoms: 1,
        ..m1
    });
    assert!(closure.materialize(&mut reserved).is_err());
    let mut m = Some(m1);
    let (credit, _) = closure.materialize(&mut m).unwrap();
    assert_eq!(credit, 100 * S);
    assert!(m.is_none());
    assert!(closure.materialize(&mut m).is_err());
    let mut n = Some(FrozenMember {
        position: Position {
            q: 21,
            basis: (21 * 2005 + 200) * S,
            ..Position::default()
        },
        ..m1
    });
    let (credit, delta) = closure.materialize(&mut n).unwrap();
    assert_eq!((credit, delta.adjustment), (0, -100 * S));
    assert_eq!(closure.receipt.finalize(0).unwrap().refund_atoms, 25);
}

#[test]
fn exact_cash_does_not_determine_the_whole_atom_custody_allocation() {
    let first = [5 * S + 6 * S / 10, 5 * S + 6 * S / 10];
    let second = [6 * S + 2 * S / 10, 5 * S];
    assert_eq!(first.iter().sum::<i128>(), second.iter().sum::<i128>());
    let whole = |a: [i128; 2]| a.iter().map(|v| v / S).sum::<i128>();
    assert_eq!((whole(first), whole(second)), (10, 11));
}
