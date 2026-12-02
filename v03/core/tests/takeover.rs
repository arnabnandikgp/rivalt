use rivalt_v03_core::{
    risk::Snapshot,
    takeover::{credit_residual, value, Receiver},
    Error, Position, SCALE,
};

#[test]
fn mark_transfers_signed_base_and_preserves_only_backed_residuals() {
    let snapshot = Snapshot {
        price: 906 * SCALE / 10,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let trader = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let receiver = Receiver {
        position: Position::default(),
        committed_cash: 12,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 2,
    };
    let plan = value(1, snapshot, trader, 10, 0, receiver).unwrap();
    assert_eq!(
        (
            plan.transferred,
            plan.trader_closed.q,
            plan.receiver_after.q
        ),
        (1, 0, 1)
    );
    assert_eq!(plan.trader_closed.trading, -94 * SCALE / 10);
    assert_eq!(plan.equity, 6 * SCALE / 10);
    assert_eq!(plan.receiver_after.basis, snapshot.price);
    let first = credit_residual(0, plan.equity).unwrap();
    let second = credit_residual(first.retained_units, plan.equity).unwrap();
    assert_eq!(
        (
            first.credit_atoms,
            second.credit_atoms,
            second.retained_units
        ),
        (0, 1, SCALE / 5)
    );
    assert_eq!(credit_residual(SCALE, 0), Err(Error::Bounds));
    assert_eq!(
        value(1, snapshot, trader, 10, 1, receiver),
        Err(Error::Restricted)
    );
    assert_eq!(
        value(
            1,
            snapshot,
            trader,
            10,
            0,
            Receiver {
                reserved_base: 1,
                ..receiver
            }
        ),
        Err(Error::Bounds)
    );
    assert_eq!(
        value(
            1,
            snapshot,
            trader,
            10,
            0,
            Receiver {
                committed_cash: 11,
                ..receiver
            }
        ),
        Err(Error::Minimum)
    );
}

#[test]
fn signed_short_at_equality_and_negative_equity_are_valued_before_cash_resolution() {
    let s = Snapshot {
        price: 100 * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let short = Position::default().fill(-1, 95 * SCALE, 0).unwrap();
    let receiver = Receiver {
        position: Position::default().fill(1, 94 * SCALE, 0).unwrap(),
        committed_cash: 10,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 1,
        stress_atoms: 2,
    };
    let equal = value(1, s, short, 10, 0, receiver).unwrap();
    assert_eq!(
        (equal.maintenance_surplus_bps, equal.equity),
        (0, 5 * SCALE)
    );
    assert_eq!(
        (equal.receiver_after.q, equal.receiver_after.trading),
        (0, 6 * SCALE)
    );
    let deficit = value(1, s, short, 1, 0, receiver).unwrap();
    assert_eq!(deficit.equity, -4 * SCALE);
    assert_eq!(value(1, s, short, 11, 0, receiver), Err(Error::Restricted));
}

#[test]
fn funded_cash_and_frozen_unpaid_claim_stay_separate() {
    use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
    let m = Snapshot {
        price: 100 * SCALE,
        index: 89 * SCALE,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let trader = Position::default().fill(1, 10 * SCALE, 0).unwrap();
    let backstop = Receiver {
        position: Position::default(),
        committed_cash: 100,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 0,
    };
    let quote = value(1, m, trader, 1, 0, backstop).unwrap();
    let pending = MarketPolicy {
        market: 1,
        status: SettlementStatus::Pending,
        epoch: 3,
        revision: 7,
    };
    let normal = MarketPolicy {
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
        ..pending
    };
    let held = quote.allocate(pending, SCALE, 0).unwrap();
    assert_eq!(
        (
            held.trader_residual.credit_atoms,
            held.trader_flat.trading,
            held.trader_flat.funding,
            held.frozen_claim_epoch,
            held.pool_units
        ),
        (1, SCALE, 0, Some(3), SCALE)
    );
    assert_eq!(held.journal.resources, 0);
    assert_eq!(quote.allocate(normal, 0, 0), Err(Error::Minimum));
    let paid = quote.allocate(normal, SCALE, 0).unwrap();
    assert_eq!(
        (
            paid.trader_residual.credit_atoms,
            paid.pool_units,
            paid.trader_flat.q,
            paid.trader_flat.trading,
            paid.required_insurance_units
        ),
        (2, 0, 0, 0, 0)
    );
    let loss = value(
        1,
        Snapshot {
            price: 896 * SCALE / 10,
            index: 0,
            ..m
        },
        Position::default().fill(1, 100 * SCALE, 0).unwrap(),
        10,
        0,
        backstop,
    )
    .unwrap();
    let deficit = loss.allocate(normal, SCALE, SCALE / 5).unwrap();
    assert_eq!(
        (
            deficit.pool_units,
            deficit.required_insurance_units,
            deficit.trader_flat.trading,
            deficit.trader_residual.retained_units
        ),
        (11 * SCALE, 4 * SCALE / 10, -4 * SCALE / 10, SCALE / 5)
    );
}

#[test]
fn notice_keeps_backstop_available_before_expiry_and_protects_existing_lots_afterward() {
    use rivalt_v03_core::takeover::ExitNotice;
    let notice = ExitNotice::default().request(10, 10).unwrap();
    let open = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    assert!(notice.accepts_new_takeover(15));
    assert!(!notice.accepts_new_takeover(20));
    assert!(!notice.can_release(19, Position::default(), 0, 0).unwrap());
    assert!(!notice.can_release(21, open, 0, 0).unwrap());
    assert!(!notice.can_release(20, Position::default(), 1, 0).unwrap());
    assert!(!notice
        .can_release(
            20,
            Position {
                trading: 1,
                ..Position::default()
            },
            0,
            0
        )
        .unwrap());
    assert!(notice.can_release(20, Position::default(), 0, 0).unwrap());
}
