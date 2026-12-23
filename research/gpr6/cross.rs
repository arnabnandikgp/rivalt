//! Integration boundary: a cross portfolio is always one indivisible review.
//! The signed whole-cell kernel is limited to isolated rows.
use rivalt_v03_core::{
    matched_fill,
    risk::{portfolio, Snapshot},
    settlement::collect_portfolio,
    Position, SCALE as U,
};

fn mark(p: i128, index: i128) -> Snapshot {
    Snapshot {
        price: p * U,
        index: index * U,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

#[test]
fn cross_funding_and_price_invalidate_both_allocations() {
    let (p, opposite) =
        matched_fill(Position::default(), Position::default(), 1, 120 * U, 0).unwrap();
    let fresh = mark(120, 0);
    assert!(portfolio(60, 0, &[(13, p, fresh), (14, p, fresh)])
        .unwrap()
        .admits(0)
        .unwrap());
    for (btc, index, cash, reserved, expected) in [
        (70, 0, 60, 0, [50, 10]),
        // ETH itself did not change. BTC recovered or accrued funding.
        (100, 0, 60, 0, [20, 40]),
        (100, 3, 60, 0, [23, 37]),
        (100, 3, 60, 10, [23, 27]),
        (100, 3, 80, 0, [23, 50]),
        (120, 0, 60, 0, [0, 50]),
    ] {
        let rows = [(13, p, mark(btc, index)), (14, p, mark(70, 0))];
        assert!(collect_portfolio(cash, reserved, &[rows[1], rows[0]]).is_err());
        let (remaining, plan) = collect_portfolio(cash, reserved, &rows).unwrap();
        assert_eq!(remaining + expected.iter().sum::<i128>(), cash);
        assert!(remaining >= reserved);
        let mut next = vec![];
        for (i, r) in plan.iter().enumerate() {
            let s = rows[i].2;
            assert_eq!(r.pool_subatoms, expected[i] * U);
            assert_eq!(r.position.q + opposite.q, 0);
            let t = |leg| portfolio(0, 0, &[(r.market, leg, s)]).unwrap().equity;
            assert_eq!(t(r.position) + t(opposite), r.pool_subatoms);
            next.push((r.market, r.position, s));
        }
        assert_eq!(
            portfolio(remaining, reserved, &next).unwrap().equity,
            portfolio(cash, reserved, &rows).unwrap().equity
        );
        let (left, repeated) = collect_portfolio(remaining, reserved, &next).unwrap();
        assert_eq!(left, remaining);
        assert!(repeated.iter().all(|v| v.pool_subatoms == 0));
    }
}

#[test]
fn reserved_principal_and_rebound_change_eligible_cash() {
    let p = Position::default().fill(1, 100 * U, 0).unwrap();
    let (cash, plan) = collect_portfolio(30, 0, &[(13, p, mark(80, 0))]).unwrap();
    assert_eq!(cash, 10);
    let now = mark(100, 0);
    let a = portfolio(cash, 0, &[(13, plan[0].position, now)]).unwrap();
    let b = portfolio(30, 0, &[(13, p, now)]).unwrap();
    assert_eq!((a.equity, a.surplus_bps), (b.equity, b.surplus_bps));
    assert_eq!((a.eligible, b.eligible), (10 * U, 30 * U));
    assert!(!a.admits(1).unwrap() && b.admits(20).unwrap());
    let (retained, blocked) = collect_portfolio(30, 15, &[(13, p, mark(80, 0))]).unwrap();
    assert_eq!((retained, blocked[0].position.trading), (15, -5 * U));
}
