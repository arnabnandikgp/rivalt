//! Unsigned arithmetic control for the pinned unified financial core.
use rivalt_v03_core::intents::{Order, Status};
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let row: Vec<u64> = line
            .unwrap()
            .split_whitespace()
            .map(|word| word.parse().unwrap())
            .collect();
        let [cancel, generation, current, revision, expected, placed_lots, placed_risk_atoms, remaining, risk_atoms, fee_left, qty, charge, total, partial] =
            <[u64; 14]>::try_from(row).unwrap();
        let order = Order {
            revision,
            generation,
            placed_lots,
            placed_risk_atoms,
            remaining,
            risk_atoms,
            fee_left,
            status: Status::Open,
        };
        let result = if cancel == 1 {
            order.cancel(expected, total, false)
        } else {
            order.fill(expected, current, qty, charge, total, partial == 1)
        };
        match result {
            Ok((o, reserved)) => println!(
                "{} {} {} {} {}",
                o.revision, o.remaining, o.risk_atoms, o.fee_left, reserved
            ),
            Err(_) => println!("refuse"),
        }
    }
}
