use rivalt_v03_core::cross_liquidation::{evaluate, take, Action};
use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
use rivalt_v03_core::risk::Snapshot;
use rivalt_v03_core::takeover::Receiver;
use rivalt_v03_core::{Error, Position, BPS, SCALE};

fn snapshot(price: i128) -> Snapshot {
    Snapshot {
        price: price * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
fn policy(id: u32, restricted: bool) -> MarketPolicy {
    MarketPolicy {
        market: id,
        status: if restricted {
            SettlementStatus::Pending
        } else {
            SettlementStatus::Normal
        },
        epoch: restricted as u64,
        revision: 1 + restricted as u64,
    }
}
fn position(q: i128, entry: i128) -> Position {
    Position::default().fill(q, entry * SCALE, 0).unwrap()
}
fn backstop() -> Receiver {
    Receiver {
        position: Position::default(),
        committed_cash: 1000,
        reserved_cash: 0,
        max_base: 10,
        reserved_base: 0,
        stress_atoms: 1,
    }
}

#[test]
fn rebound_stops_forced_transfer_before_admission_recovers() {
    let policies = [policy(1, false)];
    let mut legs = [(1, position(1, 100), snapshot(98))];
    let at_dip = evaluate(6, 0, &legs, &policies, 1).unwrap();
    assert_eq!(at_dip.action, Action::Transfer { market: 1, lots: 1 });
    assert_eq!(at_dip.health.normal.surplus_bps, -9 * SCALE * BPS / 10);
    legs[0].2 = snapshot(102);
    let rebound = evaluate(6, 0, &legs, &policies, 1).unwrap();
    assert_eq!(rebound.action, Action::Recovered);
    assert_eq!(rebound.health.normal.surplus_bps, 29 * SCALE * BPS / 10);
    assert_eq!(
        (
            rebound.health.normal.eligible,
            rebound.health.normal.initial_atoms
        ),
        (6 * SCALE, 11)
    );
    assert_eq!(
        take(6, 0, &legs, &policies, 1, 1, backstop(), 0),
        Err(Error::Restricted)
    );
}

#[test]
fn a_chunk_closes_only_through_the_first_whole_lot_above_maintenance() {
    let policies = [policy(1, false)];
    for sign in [-1, 1] {
        let p = position(10 * sign, 100);
        let legs = [(1, p, snapshot(100))];
        let chunk = take(45, 0, &legs, &policies, 1, 10, backstop(), 0).unwrap();
        assert_eq!(chunk.lots, 2 * sign); // first lot gets to H=0 and second gives positive H
        assert_eq!(
            (chunk.source_after.q, chunk.receiver_after.q),
            (8 * sign, 2 * sign)
        );
        assert_eq!(chunk.next_normal_surplus_bps, 5 * SCALE * BPS);
        let live = [(1, chunk.source_after, snapshot(100))];
        assert_eq!(
            evaluate(45, 0, &live, &policies, 10).unwrap().action,
            Action::Recovered
        );
        assert_eq!(
            take(45, 0, &live, &policies, 1, 10, backstop(), 0),
            Err(Error::Restricted)
        );
        assert_eq!(
            take(47, 0, &legs, &policies, 1, 10, backstop(), 0)
                .unwrap()
                .lots,
            sign
        );
    }
}

#[test]
fn exact_full_health_includes_idle_claims_and_orders_worst_contribution_by_market() {
    let mut legs = [
        (1, position(1, 110), snapshot(100)),
        (2, position(-1, 90), snapshot(100)),
        (
            3,
            Position {
                trading: 50 * SCALE,
                ..Position::default()
            },
            snapshot(100),
        ),
    ];
    let policies = [policy(1, false), policy(2, false), policy(3, true)];
    let review = evaluate(0, 0, &legs, &policies, 1).unwrap();
    assert!(review.health.conservative_surplus_bps < 0);
    assert_eq!(review.action, Action::Recovered);
    legs[2].1.trading = 0;
    assert_eq!(
        evaluate(10, 0, &legs, &policies, 1).unwrap().action,
        Action::Transfer { market: 1, lots: 1 }
    );
    assert_eq!(
        take(10, 0, &legs, &policies, 2, 1, backstop(), 0),
        Err(Error::Restricted)
    );
    legs[1].2 = snapshot(125);
    assert_eq!(
        evaluate(10, 0, &legs, &policies, 1).unwrap().action,
        Action::Transfer {
            market: 2,
            lots: -1
        }
    );
    assert!(evaluate(10, 0, &legs, &policies[..2], 1).is_err());
    let flat = [(
        3,
        Position {
            funding: -11 * SCALE,
            ..Position::default()
        },
        snapshot(100),
    )];
    assert_eq!(
        evaluate(10, 0, &flat, &policies[2..], 1).unwrap().action,
        Action::Flat
    );
}
