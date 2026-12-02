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

#[test]
fn insured_gap_requires_the_full_physical_draw_and_keeps_refunds_with_the_source() {
    use rivalt_v03_core::{
        default::{MarketPolicy, SettlementStatus},
        resolution::{DrawBudget, InsuranceBalances},
    };
    let snap = Snapshot {
        price: 896 * SCALE / 10,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let trader = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let backstop = Receiver {
        position: Position::default(),
        committed_cash: 20,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 0,
    };
    let plan = value(7, snap, trader, 10, 0, backstop).unwrap();
    let policy = MarketPolicy {
        market: 7,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let source = InsuranceBalances {
        market: 7,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: 0,
            limit_atoms: 1,
            drawn_atoms: 0,
        },
        insurance_tokens: 3,
        insurance_funded: 1,
        custody_tokens: 11,
        available_units: 0,
        refund_units: 0,
    };
    let insured = plan.insure(policy, source, SCALE / 5, 0).unwrap();
    let face = 4 * SCALE / 10;
    assert_eq!(insured.closure.trader_flat, Position::default());
    assert_eq!(insured.closure.trader_residual.retained_units, SCALE / 5);
    assert_eq!(
        (
            insured.settled.available_units,
            insured.settled.refund_units
        ),
        (10 * SCALE + face, SCALE - face)
    );
    assert_eq!(
        (
            insured.drawn.insurance_tokens,
            insured.settled.insurance_funded,
            insured.settled.custody_tokens
        ),
        (2, 0, 12)
    );
    assert_eq!(
        (
            insured.closure.journal.claims,
            insured.writeoff_journal.adjustment,
            insured.draw_journal.adjustment,
            insured.refund_journal.adjustment
        ),
        (10 * SCALE, -face, SCALE, 0)
    );
    let again = InsuranceBalances {
        insurance_funded: 1,
        ..insured.settled
    };
    assert!(plan.insure(policy, again, 0, 0).is_err());
    let renewed = plan
        .insure(
            policy,
            InsuranceBalances {
                custody_tokens: 22,
                ..again
            },
            0,
            1,
        )
        .unwrap();
    assert_eq!(
        (
            renewed.settled.refund_units,
            renewed.settled.insurance_funded,
            renewed.settled.budget.drawn_atoms
        ),
        (SCALE / 5, 1, 1)
    );
    assert_eq!(renewed.refund_journal.adjustment, -SCALE);
    assert!(plan
        .insure(
            policy,
            InsuranceBalances {
                insurance_funded: 0,
                ..source
            },
            0,
            0
        )
        .is_err());
    assert!(plan
        .insure(
            policy,
            InsuranceBalances {
                market: 8,
                ..source
            },
            0,
            0
        )
        .is_err());
    let deeper = value(
        7,
        Snapshot {
            price: 80 * SCALE,
            ..snap
        },
        trader,
        10,
        0,
        backstop,
    )
    .unwrap();
    assert!(deeper.insure(policy, source, 0, 0).is_err());
    let funded = InsuranceBalances {
        insurance_funded: 10,
        insurance_tokens: 10,
        budget: DrawBudget {
            limit_atoms: 10,
            ..source.budget
        },
        ..source
    };
    assert_eq!(
        deeper
            .insure(policy, funded, 0, 0)
            .unwrap()
            .settled
            .available_units,
        20 * SCALE
    );
}

#[test]
fn exact_funded_lane_health_matches_signed_keys_and_compressed_cash() {
    use rivalt_v03_core::{
        cohort::FundedCohort,
        risk::{portfolio_funded, FundedContribution},
    };
    let s = Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    for sign in [-1, 1] {
        let p = Position::default().fill(sign, 100 * SCALE, 0).unwrap();
        let cash = 56 * SCALE / 10;
        let h = portfolio_funded(cash, 0, &[(1, p, s)]).unwrap();
        assert_eq!(
            (h.equity, h.surplus_bps, h.eligible, h.initial_atoms),
            (cash, 6000 * SCALE, cash, 10)
        );
        assert!(!h.admits(0).unwrap());
        let c = FundedContribution::from_funded(p, cash).unwrap();
        assert_eq!(c.surplus_bps(s).unwrap(), h.surplus_bps);
        assert_eq!(c.tick(SCALE).unwrap().0, if sign > 0 { 94 } else { 105 });
        let compressed = FundedCohort::default()
            .insert(c, 2)
            .unwrap()
            .insert(c, 2)
            .unwrap();
        assert_eq!(
            (compressed.q, compressed.w, compressed.cash),
            (2 * sign, 2 * c.w, (2 * cash) as u128)
        );
        assert_eq!(compressed.remove(c, 1).unwrap().cash, cash as u128);
        let barely_short = portfolio_funded(10 * SCALE - 1, 0, &[(1, p, s)]).unwrap();
        assert!(!barely_short.admits(0).unwrap());
        assert!(portfolio_funded(10 * SCALE, 0, &[(1, p, s)])
            .unwrap()
            .admits(0)
            .unwrap());
    }
}
