use rivalt_v03_core::{risk::*, settlement::*, *};

fn mark(price: i128, index: i128) -> Snapshot {
    Snapshot {
        price,
        index,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
fn p(q: i128, basis: i128) -> Position {
    Position {
        q,
        basis,
        ..Position::default()
    }
}

#[test]
fn t01_to_t05_and_gap() {
    for (side, expected) in [(1, 90_000), (-1, 110_000)] {
        let q = side * 100_000;
        let pos = Position::default().fill(q, 100_000 * SCALE, 0).unwrap();
        let cash = 1000 * PRICE_SUBATOMS_PER_ATOM;
        let c = Contribution::isolated(pos, cash).unwrap();
        assert_eq!(c.w, expected * SCALE * q);
        for m in [
            mark(100_000 * SCALE, 0),
            mark(88_000 * SCALE, 0),
            mark(95_000 * SCALE, 500 * SCALE),
        ] {
            let h = portfolio(cash, 0, &[(0, pos, m)]).unwrap();
            assert_eq!(h.surplus_bps, c.surplus_bps(m).unwrap());
            let checkpoint = pos.realize_funding(m.index).unwrap();
            assert_eq!(Contribution::isolated(checkpoint, cash).unwrap(), c);
        }
        if side == 1 {
            let m = mark(88_000 * SCALE, 0);
            assert_eq!(
                portfolio(cash, 0, &[(0, pos, m)]).unwrap().equity,
                -200 * PRICE_SUBATOMS_PER_ATOM * SCALE
            );
            let collected = collect(pos, m.price, m.index, cash, 0, 0).unwrap();
            assert_eq!(
                collected.position.trading,
                -200 * PRICE_SUBATOMS_PER_ATOM * SCALE
            );
            assert_eq!(
                Contribution::isolated(collected.position, collected.cash)
                    .unwrap()
                    .w,
                c.w
            );
        }
    }
}

#[test]
fn exact_equality_and_required_funded_atoms() {
    let mut m = mark(SCALE, 0);
    m.maintenance_bps = 5000;
    m.initial_bps = 5000;
    let position = p(1, SCALE);
    let h = portfolio(1, 0, &[(0, position, m)]).unwrap();
    assert_eq!(h.surplus_bps, 5000 * SCALE);
    assert!(h.admits(0).unwrap());
    assert_eq!(h.initial_atoms, 1);
    let tiny = p(1, PRICE_QUANTUM);
    let h = portfolio(0, 0, &[(0, tiny, mark(PRICE_QUANTUM, 0))]).unwrap();
    assert_eq!(h.initial_atoms, 1);
    assert!(!h.admits(0).unwrap());
    for (offset, sign) in [(-1, -1), (0, 0), (1, 1)] {
        let pos = Position {
            trading: offset,
            ..p(2, SCALE)
        };
        assert_eq!(
            portfolio(0, 0, &[(0, pos, m)])
                .unwrap()
                .surplus_bps
                .signum(),
            sign
        );
    }
}

#[test]
fn t08_to_t12_interval_bounds() {
    let mut m = mark(94_755 * PRICE_QUANTUM, 0);
    m.maintenance_bps = 0;
    assert!(!fully_breached(true, 94_700 * PRICE_QUANTUM, 94_800 * PRICE_QUANTUM, m).unwrap());
    let states = [94_720, 94_750, 94_790]
        .map(|k| Contribution::isolated(p(1, k * PRICE_QUANTUM), 0).unwrap());
    let total = states
        .into_iter()
        .try_fold(Contribution::default(), Contribution::add_member)
        .unwrap();
    assert_eq!(
        total.surplus_bps(m).unwrap(),
        states
            .iter()
            .map(|c| c.surplus_bps(m).unwrap())
            .sum::<i128>()
    );
    assert_eq!(
        states.map(|c| c.surplus_bps(m).unwrap() <= 0),
        [false, false, true]
    );
    assert_eq!(receipt_bounds(50, 90000, 90025, 89990).unwrap(), (0, 1750));
    assert_eq!(receipt_bounds(50, 90000, 90025, 90010).unwrap(), (500, 750));
    assert_eq!(
        receipt_bounds(-50, 90000, 90025, 90010).unwrap(),
        (750, 500)
    );
    let members = [p(1, 90000 * PRICE_QUANTUM), p(1, 90200 * PRICE_QUANTUM)];
    let claims = members.map(|l| l.open(90100 * PRICE_QUANTUM).unwrap());
    assert_eq!(claims, [100 * PRICE_QUANTUM, -100 * PRICE_QUANTUM]);
    assert_eq!(claims.iter().sum::<i128>(), 0);
    assert_eq!(
        Contribution {
            q: 1,
            w: -1,
            cash: 0
        }
        .tick(25)
        .unwrap(),
        (-1, -1, 63)
    );
}

#[test]
fn matched_fill_keeps_intermediate_exposure_and_claims() {
    let (a, b) = matched_fill(
        Position::default(),
        Position::default(),
        3,
        4 * PRICE_QUANTUM,
        0,
    )
    .unwrap();
    let (a, b) = matched_fill(a, b, 2, 7 * PRICE_QUANTUM, -2).unwrap();
    let (a, b) = matched_fill(a, b, -4, 9 * PRICE_QUANTUM, 1).unwrap();
    assert_eq!((a.q, b.q), (1, -1));
    let (a, b) = matched_fill(a, b, -3, 8 * PRICE_QUANTUM, 2).unwrap();
    assert_eq!(
        (a.basis, b.basis),
        (-16 * PRICE_QUANTUM, 16 * PRICE_QUANTUM)
    );
    assert!(matched_fill(a, b, i128::MIN, 1, 0).is_err());
}

#[test]
fn funding_netting_partial_close_and_funded_fee() {
    let a = Position::default().fill(10, 100 * SCALE, 0).unwrap();
    assert_eq!(
        fund(a, 150 * SCALE, 0, 0, 1000, 500, 1, false),
        Err(Error::Minimum)
    );
    let closed = a.fill(-4, 150 * SCALE, 0).unwrap();
    assert_eq!(
        (closed.trading, closed.open(150 * SCALE).unwrap()),
        (200 * SCALE, 300 * SCALE)
    );
    let pay = fund(closed, 150 * SCALE, 0, 0, 1000, 500, 0, false).unwrap();
    assert_eq!((pay.paid, pay.cash, pay.pool), (200, 200, 800));
    assert_eq!(
        fund(
            pay.position,
            150 * SCALE,
            0,
            pay.cash,
            pay.pool,
            1,
            1,
            false
        ),
        Err(Error::Minimum)
    );
    let mixed = Position {
        trading: -7 * SCALE,
        funding: 3 * SCALE,
        ..Position::default()
    };
    let x = collect(mixed, SCALE, 0, 4, 2, 0).unwrap();
    assert_eq!(
        (x.cash, x.pool, x.position.trading, x.position.funding),
        (2, 2, -2 * SCALE, 0)
    );
    assert_eq!(route_fee(1).unwrap(), 1);
    assert_eq!(route_fee(2 * 2000 * SCALE).unwrap(), 1);
    assert_eq!(classify_fee(1, 3).unwrap(), (1, 0, 0));
}

#[test]
fn flat_fraction_is_attributed_once() {
    let debt = Position {
        trading: -2 * SCALE / 5,
        ..Position::default()
    };
    let plan = collect_flat_fraction(&[debt], 0, 1, 0).unwrap();
    assert_eq!(plan.cash, 0);
    assert_eq!(plan.position, Position::default());
    assert_eq!(
        (plan.pool_credit_subatoms, plan.dust_credit_subatoms),
        (2 * SCALE / 5, 3 * SCALE / 5)
    );
    assert!(collect_flat_fraction(&[plan.position], 0, 1, 0).is_err());
    assert!(collect_flat_fraction(&[p(1, 1), debt], 1, 1, 0).is_err());
    assert!(collect_flat_fraction(&[debt], 0, 1, 1).is_err());
}

#[test]
fn caps_flat_and_impossible_arithmetic_reject() {
    assert!(p(i128::MIN, 0).fill(1, 1, 0).is_err());
    assert!(p(MAX_LOTS, 1).fill(1, 1, 0).is_err());
    assert!(p(0, 1).validate().is_err());
    let flat = Position {
        trading: -10 * SCALE,
        ..Position::default()
    };
    let long = p(1, 10 * SCALE);
    let m = mark(20 * SCALE, 0);
    let h = portfolio(10, 0, &[(0, long, m), (1, flat, m)]).unwrap();
    assert_eq!((h.equity, h.eligible), (10 * SCALE, 0));
    assert!(!h.admits(0).unwrap());
    assert!(portfolio(1, 0, &[(1, long, m), (1, flat, m)]).is_err());
    assert!(receipt_bounds(i128::MAX, 0, 2, 3).is_err());
}
