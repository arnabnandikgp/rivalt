//! Direct controls with the actual schema-7 financial primitives.
use rivalt_gpr2_lab::{denominator, pro_rata};
use rivalt_v03_core::{
    cohort::FundedCohort,
    default::{MarketPolicy, SettlementStatus},
    receipt::Receipt,
    resolution::{DrawBudget, InsuranceBalances},
    risk::{FundedContribution, Snapshot},
    takeover::{value, Receiver},
    Error, Position, SCALE as U,
};

fn mark() -> Snapshot {
    Snapshot {
        price: 100 * U,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

#[test]
fn counterfactual_preserves_a_real_flat_debt_and_cannot_insure_it() {
    for q in [-1, 1] {
        let src = Position {
            q,
            basis: q * 100 * U + 2 * U,
            ..Default::default()
        };
        let recv = Receiver {
            position: Position::default(),
            committed_cash: 100,
            reserved_cash: 0,
            max_base: 1,
            reserved_base: 0,
            stress_atoms: 1,
        };
        let p = MarketPolicy {
            market: 1,
            epoch: 0,
            revision: 1,
            status: SettlementStatus::Normal,
        };
        let pending = p.observe_isolated(1, src, mark()).unwrap();
        let v = value(1, mark(), src, 1, 0, recv).unwrap();
        let plan = v.allocate(pending.policy, 0, 0).unwrap();
        // The release adapter requires zero required_insurance_units here.
        assert_eq!(
            (
                plan.required_insurance_units,
                plan.pool_units,
                plan.trader_flat.trading
            ),
            (U, U, -U)
        );
        assert_eq!(
            (v.receiver_after.q, v.receiver_after.basis),
            (q, 100 * q * U)
        );
        let empty = InsuranceBalances {
            market: 1,
            custody_shard: 0,
            budget: DrawBudget {
                funding_epoch: 1,
                limit_atoms: 1,
                drawn_atoms: 0,
            },
            insurance_tokens: 0,
            insurance_funded: 0,
            custody_tokens: 101,
            available_units: 0,
            refund_units: 0,
        };
        assert!(v.insure(pending.policy, empty, 0, 1).is_err());
        let paid = v
            .insure(
                pending.policy,
                InsuranceBalances {
                    insurance_funded: 1,
                    insurance_tokens: 1,
                    ..empty
                },
                0,
                1,
            )
            .unwrap();
        assert_eq!(paid.closure.trader_flat, Position::default());
        assert_eq!(paid.closure.pool_units, 2 * U);
        assert_eq!(
            paid.draw_journal.adjustment + paid.writeoff_journal.adjustment,
            0
        );
        assert_eq!(
            value(1, mark(), src, 1, 1, recv).unwrap_err(),
            Error::Restricted
        );
        assert_eq!(
            value(
                1,
                mark(),
                src,
                1,
                0,
                Receiver {
                    committed_cash: 10,
                    ..recv
                }
            )
            .unwrap_err(),
            Error::Minimum
        );
    }
}

#[test]
fn normalize_outside_receipts_before_and_after_materialization() {
    for equity in [U, -4 * U / 10] {
        // Receipt cash 10. Its profit component is equity minus 10.
        // A separate flat default owes 2. Winners hold the two offsetting credits.
        let basis = 110 * U - equity;
        let pos = Position {
            q: 1,
            basis,
            ..Default::default()
        };
        let term = FundedContribution::from_funded(pos, 10 * U).unwrap();
        let cell = FundedCohort::default().insert(term, 10).unwrap();
        let a = term.tick(U).unwrap().0 * U;
        let (rec, j) = Receipt::commit(cell, a, a + U, mark(), 0, 1).unwrap();
        let reserve = rec.reserves();
        let expected = 10 * U - equity + 2 * U;
        let available = reserve.available_units;
        let excluded = reserve.claim_units + reserve.refund_units;
        let outside_t = rec.signed_remaining();
        let prior_x = j.adjustment;
        let effective_x = prior_x + outside_t - excluded;
        assert_eq!(j.resources, available + excluded);
        assert_eq!(available, 10 * U - equity);
        assert_eq!(
            denominator(available, 2 * U, effective_x, 0),
            Some(expected)
        );
        assert_ne!(denominator(j.resources, 2 * U, prior_x, 0), Some(expected));
        let (paid, d) = rec.materialize(equity).unwrap();
        let finish = paid.finalize(0).unwrap();
        let after_x = prior_x + d.adjustment + finish.journal.adjustment;
        assert_eq!(after_x, finish.source_units);
        assert_eq!(finish.source_units, if equity < 0 { 6 * U / 10 } else { 0 });
        assert_eq!(
            denominator(available, 2 * U, after_x - finish.source_units, 0),
            Some(expected)
        );
    }
}

#[test]
fn incomplete_and_nonimpairment_paths_fail_closed() {
    assert_eq!(denominator(80, 20, 0, 1), None);
    assert_eq!(denominator(0, 0, 0, 0), None);
    assert_eq!(denominator(i128::MAX, 1, 0, 0), None);
    assert_eq!(denominator(101, 10, 11, 0), None);
    assert_eq!(pro_rata(1, 0, 0), None);
    assert_eq!(pro_rata(101, 80, 100), None);
    assert_eq!(pro_rata(100, 0, 100), Some(0));
    assert_eq!(pro_rata(60, 100, 120), Some(50));
}

#[test]
fn separate_transfer_from_loss_and_preserve_the_hedge() {
    // Long entered 102, mark 100, cash 1. Opposing short has no profit.
    // A third, flat claimant owns 2 from an earlier trade.
    use rivalt_v03_core::adl::full_pair;
    let long = Position {
        q: 1,
        basis: 102 * U,
        ..Position::default()
    };
    let short = Position {
        q: -1,
        basis: -100 * U,
        ..Position::default()
    };
    assert!(full_pair(mark(), long, U, short, 0).is_err());
    let receiver = Receiver {
        position: Position::default(),
        committed_cash: 12,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 1,
    };
    let v = value(1, mark(), long, 1, 0, receiver).unwrap();
    let p = MarketPolicy {
        market: 1,
        epoch: 1,
        revision: 2,
        status: SettlementStatus::Pending,
    };
    let alloc = v.allocate(p, 0, 0).unwrap();
    assert_eq!(alloc.trader_flat.trading, -U);
    assert_eq!(alloc.pool_units, U);
    assert_eq!(v.receiver_after.q + short.q, 0);
    assert_eq!(denominator(alloc.pool_units, U, 0, 0), Some(2 * U));
    // Same total loss with a profitable opposing short and no third-party profit.
    // A successful ADL already discharged the debt. No second impairment.
    let other = Position {
        basis: -102 * U,
        ..short
    };
    let plan = full_pair(mark(), long, U, other, 0).unwrap();
    assert_eq!(plan.sacrificed_profit, U);
    assert_eq!(plan.opposite_after.q, 0);
    assert_eq!(plan.opposite_after.trading, plan.pool_after);
}

#[test]
fn rebased_history_preserves_later_trading_and_funding() {
    let x = Position {
        q: 10,
        basis: 29400 * U,
        ..Position::default()
    };
    let other = Position {
        q: -10,
        basis: -29400 * U,
        ..Position::default()
    };
    let p = 3000 * U;
    let g = x.open(p).unwrap();
    let award = pro_rata(g as u128, 500 * U as u128, g as u128).unwrap() as i128;
    assert_eq!(award, 500 * U);
    let mut a = Position {
        q: x.q,
        basis: p * x.q,
        ..Position::default()
    };
    let mut b = Position {
        q: other.q,
        basis: p * other.q,
        ..Position::default()
    };
    let mut earned = 0;
    // Track the exact share remaining over all current inventory. The second
    // partial close takes 1/9 of the remaining 350 after the two new lots.
    let (mut numerator, mut denominator) = (1, 1);
    for (dq, px, f, expected) in [
        (-3, 3010, 1, 150 * U),
        (2, 3010, 1, 150 * U),
        (-1, 3010, 1, 150 * U + 350 * U / 9),
        (-10, 3010, 2, 500 * U),
    ] {
        let before = a.q;
        (a, b) = rivalt_v03_core::matched_fill(a, b, dq, px * U, f * U).unwrap();
        if before.signum() != a.q.signum() {
            numerator = 0;
        } else if a.q.abs() < before.abs() {
            numerator *= a.q.abs();
            denominator *= before.abs();
        }
        earned = award * (denominator - numerator) / denominator;
        assert_eq!(earned, expected);
        assert_eq!(a.q + b.q, 0);
        assert_eq!(
            a.open(px * U).unwrap()
                + a.trading
                + a.funding
                + b.open(px * U).unwrap()
                + b.trading
                + b.funding,
            0
        );
    }
    assert_eq!(a.q, -2);
    assert_eq!((a.trading, a.funding, earned), (100 * U, -18 * U, 500 * U));
}
