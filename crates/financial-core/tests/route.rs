use rivalt_v03_core::{risk::Snapshot, routing::*, Position, PRICE_QUANTUM, SCALE};

fn candidate(id: u32) -> Candidate {
    Candidate {
        id,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    }
}
fn check_reversal(a: u64, b: u64) {
    let limits = Limits {
        candidates: [candidate(12), candidate(13)],
        buy: true,
        quantity: 2,
        all_in: 201,
        max_fee: 1,
        execution: Execution::Best,
    };
    let snap = Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let trader = [(
        0,
        Position::default().fill(-1, 100 * SCALE, 0).unwrap(),
        snap,
    )];
    let blank = [(0, Position::default(), snap)];
    let part = |id: u8, legs| Participant {
        id: [id; 32],
        cash: 200,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        restricted_markets: &[],
        base_limit: 10,
        legs,
    };
    let quote = |id, atoms| Quote {
        candidate: candidate(id),
        live: true,
        lots: 1,
        gross_atoms: atoms,
    };
    let result = plan_route(
        0,
        0,
        &limits,
        [quote(12, a), quote(13, b)],
        part(0, &trader),
        [part(1, &blank), part(2, &blank)],
    )
    .unwrap();
    assert_eq!(result.totals.fee_atoms, 1);
    assert_eq!(result.trader.cash, 199);
    assert_eq!(
        result.trader.position,
        Position {
            q: 1,
            basis: 100 * SCALE,
            ..Position::default()
        }
    );
    for (maker, gross) in result.makers.into_iter().zip([a, b]) {
        let leg = maker.unwrap();
        assert_eq!(leg.position.basis, -i128::from(gross) * SCALE);
        assert_eq!(leg.cash, 200);
    }
    let mut tight = part(2, &blank);
    tight.base_limit = 0;
    assert!(plan_route(
        0,
        0,
        &limits,
        [quote(12, a), quote(13, b)],
        part(0, &trader),
        [part(1, &blank), tight]
    )
    .is_err());
}
#[test]
fn exact_route_price_is_invariant_to_maker_order() {
    check_reversal(90, 110);
    check_reversal(110, 90);
}
#[test]
fn fractional_close_credit_rounds_down_and_reopen_retains_exact_remainder() {
    let short = Position::default().fill(-1, PRICE_QUANTUM, 0).unwrap();
    let long = short.fill_notional(3, 7 * PRICE_QUANTUM, 0).unwrap();
    assert_eq!(
        (long.q, long.basis, long.trading),
        (2, 4 * PRICE_QUANTUM, -2 * PRICE_QUANTUM)
    );
    let long = Position::default().fill(1, PRICE_QUANTUM, 0).unwrap();
    let short = long.fill_notional(-3, 7 * PRICE_QUANTUM, 0).unwrap();
    assert_eq!(
        (short.q, short.basis, short.trading),
        (-2, -5 * PRICE_QUANTUM, PRICE_QUANTUM)
    );
}

#[test]
fn flat_cross_claims_do_not_pay_fees_or_cancel_a_loss_in_another_market() {
    let limit = Limits {
        candidates: [candidate(1)],
        buy: true,
        quantity: 1,
        all_in: 101,
        max_fee: 1,
        execution: Execution::Explicit([1]),
    };
    let snap = Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let market = (0, Position::default(), snap);
    let plus = (
        1,
        Position {
            trading: 100 * SCALE,
            ..Position::default()
        },
        snap,
    );
    let minus = (
        2,
        Position {
            funding: -5 * SCALE,
            ..Position::default()
        },
        snap,
    );
    let cross = [market, plus, minus];
    let blank = [market];
    let account = |id, cash, legs| Participant {
        id: [id; 32],
        cash,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        restricted_markets: &[],
        base_limit: 10,
        legs,
    };
    let quotes = [Quote {
        candidate: candidate(1),
        live: true,
        lots: 1,
        gross_atoms: 100,
    }];
    // Exactly 1 fee + 5 unfunded debt + 10 initial margin.
    for cash in [0, 1, 15] {
        assert!(plan_route(
            0,
            0,
            &limit,
            quotes,
            account(0, cash, &cross),
            [account(1, 100, &blank)]
        )
        .is_err());
    }
    let ok = plan_route(
        0,
        0,
        &limit,
        quotes,
        account(0, 16, &cross),
        [account(1, 100, &blank)],
    )
    .unwrap();
    assert_eq!(ok.trader.after.eligible, 10 * SCALE);
    assert_eq!(ok.trader.after.equity, 110 * SCALE);
    let mut reserved = account(0, 16, &cross);
    reserved.extra_risk_reservation = 1;
    assert!(plan_route(0, 0, &limit, quotes, reserved, [account(1, 100, &blank)]).is_err());
}

#[test]
fn funded_maker_stress_is_separate_from_im_and_maintenance() {
    let snap = Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let legs = [(0, Position::default(), snap)];
    let trader = Participant {
        id: [0; 32],
        cash: 11,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        restricted_markets: &[],
        base_limit: 4,
        legs: &legs,
    };
    let order = Limits {
        candidates: [candidate(1)],
        buy: true,
        quantity: 1,
        all_in: 101,
        max_fee: 1,
        execution: Execution::Best,
    };
    let quotes = [Quote {
        candidate: candidate(1),
        live: true,
        lots: 1,
        gross_atoms: 100,
    }];
    let run = |rate, cash| {
        plan_route(
            0,
            rate,
            &order,
            quotes,
            trader,
            [Participant {
                id: [1; 32],
                cash,
                ..trader
            }],
        )
    };
    assert!(run(200, 11).is_err());
    let exact = run(200, 12).unwrap().makers[0].unwrap();
    assert_eq!(exact.after, run(0, 12).unwrap().makers[0].unwrap().after);
    assert!(run(200, 14).is_ok());
    assert!(run(201, 12).is_err());
    assert!(run(201, 13).is_ok());
    assert!(run(10001, 1000).is_err());

    // Same one-lot sell now increases the maker's short to two lots.
    let short = [(
        0,
        Position::default().fill(-1, 100 * SCALE, 0).unwrap(),
        snap,
    )];
    let with_inventory = |legs, cash, rate| {
        plan_route(
            0,
            rate,
            &order,
            quotes,
            trader,
            [Participant {
                id: [1; 32],
                cash,
                legs,
                ..trader
            }],
        )
    };
    assert!(with_inventory(&short, 23, 200).is_err());
    assert!(with_inventory(&short, 24, 200).is_ok());
    // A pure reduction from long two to long one is assessed under ordinary reduction rules.
    let long = [(
        0,
        Position::default().fill(2, 100 * SCALE, 0).unwrap(),
        snap,
    )];
    assert!(with_inventory(&long, 10, 10_000).is_ok());
}
