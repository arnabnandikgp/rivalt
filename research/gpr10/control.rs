//! Use release accounting for the full-pair control. This is the arithmetic
//! ceiling on a book supplied at the second shock, not an authorization.
use rivalt_v03_core::{adl::full_pair, risk::Snapshot, Position, SCALE as U};
include!("math.rs");

fn main() {
    let mark = Snapshot {
        price: 55 * U,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    for size in [500i128, 1500, 5000] {
        let n = 3 * size / 4;
        let s = size - n;
        let b = 2 * n + 2 - s;
        let mut possible = 0;
        let mut bound_to_r = 0;
        let mut avoided = 0;
        for (lots, cash, count) in [(1, 23, n - 1), (2, 22, 1), (n, 30 * n, 1)] {
            let source = Position::default().fill(lots, 88 * U, 0).unwrap();
            for (short, available) in [(1, s), (b, 1)] {
                let mut profit = Position::default().fill(-short, 88 * U, 0).unwrap();
                if short == 1 {
                    profit.trading = 24 * U;
                }
                let plan = full_pair(mark, source, cash * U, profit, 0);
                assert_eq!(plan.is_ok(), lots == 1 && short == 1);
                if let Ok(p) = plan {
                    assert_eq!(p.opposite_after.trading, 47 * U);
                    assert_eq!(p.aggregate_notional, 65 * U);
                    possible += p.closed_lots * count.min(available);
                    avoided += p.sacrificed_profit * count.min(available);
                    if lots == n {
                        bound_to_r += p.closed_lots;
                    }
                }
            }
        }
        let required = 2 * n + 1;
        assert_eq!(oldest_first(required, s, b), Some((s, b - 1)));
        let collected = (53 * n + 32) * U;
        let (award, large, locked, dust) = apportion(collected, s, b).unwrap();
        println!(
            "{size} {bound_to_r} {possible} {} {award} {large} {locked} {dust}",
            avoided / U
        );
    }
    // Separately test the case where the price rule, not size, matters.
    let long = Position::default().fill(1, 57 * U, 0).unwrap();
    let mut flat_gain = Position::default().fill(-1, 55 * U, 0).unwrap();
    flat_gain.trading = 100 * U;
    assert!(full_pair(mark, long, U, flat_gain, 0).is_err());
    let rich = Position::default().fill(-1, 57 * U, 0).unwrap();
    assert!(full_pair(mark, long, U, rich, 0).is_ok());
    for (side, price) in [(1, 55), (-1, 121)] {
        let x = Position::default().fill(side * 3, 88 * U, 0).unwrap();
        let y = Position::default().fill(-side * 5, 88 * U, 0).unwrap();
        let p = x.fill(-side * 3, price * U, 0).unwrap();
        let q = y.fill(side * 3, price * U, 0).unwrap();
        assert_eq!(p.q + q.q, x.q + y.q);
        assert_eq!(p.trading + q.trading, 0);
        assert_eq!(p.trading, -99 * U);
    }
}
