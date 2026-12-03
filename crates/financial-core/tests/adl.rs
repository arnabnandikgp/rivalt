use rivalt_v03_core::adl::full_pair;
use rivalt_v03_core::risk::Snapshot;
use rivalt_v03_core::{Error, Position, MAX_CASH, PRICE_QUANTUM, SCALE};

fn market(price: i128, index: i128) -> Snapshot {
    Snapshot {
        price: price * SCALE,
        index,
        initial_bps: 1000,
        maintenance_bps: 500,
    }
}

fn opened(q: i128, entry: i128) -> Position {
    Position {
        q,
        basis: q * entry * SCALE,
        ..Position::default()
    }
}

#[test]
fn exact_bankruptcy_notional_is_identical_on_both_sides() {
    for sign in [-1, 1] {
        let source = opened(3 * sign, 100);
        let other = opened(-3 * sign, 100);
        let result = full_pair(market(100 - sign, 0), source, SCALE, other, 7 * SCALE).unwrap();
        assert_eq!(result.closed_lots, 3);
        assert_eq!(result.aggregate_notional, (300 - sign) * SCALE);
        assert_eq!(result.sacrificed_profit, 2 * SCALE);
        assert_eq!(
            result.opposite_after,
            Position {
                trading: SCALE,
                ..Position::default()
            }
        );
        assert_eq!(result.collected_units, SCALE);
        assert_eq!(result.pool_after, 8 * SCALE);
        assert_eq!(
            (
                result.journal.claims,
                result.journal.resources,
                result.journal.adjustment
            ),
            (SCALE, SCALE, 0)
        );
        assert!(full_pair(
            market(100 - sign, 0),
            Position::default(),
            0,
            result.opposite_after,
            result.pool_after
        )
        .is_err());
    }
}

#[test]
fn t17_only_the_positive_claim_absorbs_the_mark_deficit() {
    // A lot is 0.01 BTC. Ten lots entered at 1000 quote atoms/lot.
    let trader = opened(10, 1000);
    let winner = opened(-10, 1000);
    let plan = full_pair(market(880, 0), trader, 1000 * SCALE, winner, 0).unwrap();
    assert_eq!(plan.aggregate_notional, 9000 * SCALE);
    assert_eq!(plan.sacrificed_profit, 200 * SCALE);
    assert_eq!(plan.opposite_after.trading, 1000 * SCALE);
    assert_eq!(plan.collected_units, 1000 * SCALE);
    assert_eq!(plan.pool_after, 1000 * SCALE);
    assert_eq!(plan.journal.adjustment, 0);
}

#[test]
fn exact_lane_residual_and_funding_do_not_round_to_the_execution_quantum() {
    let left = opened(3, 100);
    let right = opened(-3, 100);
    let lane_units = SCALE + 1;
    let plan = full_pair(market(99, 1), left, lane_units, right, 0).unwrap();
    // Source funding owes three fine units. The remaining trading debt is SCALE-2.
    assert_eq!(plan.aggregate_notional, 299 * SCALE + 2);
    assert_eq!(plan.collected_units, lane_units);
    assert_eq!(
        plan.opposite_after.trading + plan.opposite_after.funding,
        lane_units
    );
    assert_eq!(plan.pool_after, lane_units);
    if PRICE_QUANTUM > 2 {
        assert_ne!(plan.aggregate_notional % PRICE_QUANTUM, 0);
    }
}

#[test]
fn ineligible_pairs_and_capacity_bounds_refuse() {
    let left = opened(3, 100);
    let right = opened(-3, 100);
    assert_eq!(
        full_pair(market(100, 0), left, SCALE, right, 0),
        Err(Error::Restricted)
    );
    assert_eq!(
        full_pair(market(99, 0), left, SCALE, opened(-2, 100), 0),
        Err(Error::Restricted)
    );
    assert_eq!(
        full_pair(market(99, 0), left, SCALE, opened(3, 100), 0),
        Err(Error::Restricted)
    );
    assert_eq!(
        full_pair(market(99, 0), left, SCALE, opened(-3, 99), 0),
        Err(Error::Restricted)
    );
    let flat_debt = Position {
        trading: -SCALE,
        ..Position::default()
    };
    assert_eq!(
        full_pair(market(99, 0), flat_debt, 0, Position::default(), 0),
        Err(Error::Restricted)
    );
    assert_eq!(
        full_pair(market(99, 0), left, SCALE, right, MAX_CASH * SCALE),
        Err(Error::Bounds)
    );
    let credit = Position {
        trading: 10 * SCALE,
        ..opened(1, 1)
    };
    let debtor = Position {
        trading: -3 * SCALE,
        ..opened(-1, 1)
    };
    assert_eq!(
        full_pair(market(2, 0), debtor, 0, credit, 0),
        Err(Error::Restricted)
    );
}

#[test]
fn previous_realized_profit_is_protected_and_exact_open_profit_can_cover() {
    let left = opened(1, 100);
    for (trading, funding) in [(2 * SCALE, 0), (0, 2 * SCALE)] {
        let old_credit = Position {
            trading,
            funding,
            ..opened(-1, 98)
        };
        assert_eq!(
            full_pair(market(98, 0), left, SCALE, old_credit, 0),
            Err(Error::Restricted)
        );
        let enough = Position {
            basis: -99 * SCALE,
            ..old_credit
        };
        let plan = full_pair(market(98, 0), left, SCALE, enough, 0).unwrap();
        assert_eq!(plan.sacrificed_profit, SCALE);
        assert_eq!(
            (plan.opposite_after.trading, plan.opposite_after.funding),
            (trading, funding)
        );
        let one_tick_short = Position {
            basis: -99 * SCALE + PRICE_QUANTUM,
            ..old_credit
        };
        assert_eq!(
            full_pair(market(98, 0), left, SCALE, one_tick_short, 0),
            Err(Error::Restricted)
        );
    }
}
