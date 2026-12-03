//! CPU timing only. Fixed seeded arithmetic inputs; no SBF or transaction.
use rivalt_v03_core::{
    risk::{portfolio, Snapshot},
    Position, SCALE,
};
use std::{hint::black_box, time::Instant};
fn main() {
    let count = 100_000;
    let p = Position::default().fill(3, 100 * SCALE, 0).unwrap();
    let m = Snapshot {
        price: 99 * SCALE,
        index: -SCALE,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let start = Instant::now();
    for i in 0..count {
        black_box(
            black_box(p)
                .fill(-1, black_box(99 * SCALE + i), m.index)
                .unwrap(),
        );
    }
    println!(
        "partial_fill ns/call over {count} iterations: {}",
        start.elapsed().as_nanos() / count as u128
    );
    let start = Instant::now();
    for _ in 0..count {
        black_box(portfolio(100, 0, black_box(&[(0, p, m)])).unwrap());
    }
    println!(
        "one_leg_health ns/call over {count} iterations: {}",
        start.elapsed().as_nanos() / count as u128
    );
}
