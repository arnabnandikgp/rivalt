use rivalt_v03_core::{
    risk::{portfolio_funded, Snapshot},
    takeover::Receiver,
    Position, SCALE,
};
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let v: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|s| s.parse().unwrap())
            .collect();
        let [cap, cash, q, old, price, delta]: [i128; 6] = v.try_into().unwrap();
        let p = if q == 0 {
            Position::default()
        } else {
            Position::default().fill(q, old * SCALE, 0).unwrap()
        };
        let snap = Snapshot {
            price: price * SCALE,
            index: 0,
            maintenance_bps: 500,
            initial_bps: 1000,
        };
        let receiver = Receiver {
            position: p,
            committed_cash: cash,
            reserved_cash: 0,
            max_base: cap,
            reserved_base: 0,
            stress_atoms: 2,
        };
        let health = portfolio_funded(cash * SCALE, 0, &[(1, p, snap)]).unwrap();
        let pass = receiver.accept(1, snap, delta, 0).is_ok();
        println!(
            "{} {} {}",
            health.equity / SCALE,
            health.surplus_bps / SCALE,
            pass as u8
        );
    }
}
