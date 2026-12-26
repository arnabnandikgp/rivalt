//! Deterministic adapter for the financial-core correspondence suite.
//! Each row returns one plan or a refusal. No account writes.
use rivalt_v03_core::{risk::Snapshot, Error, Result, SCALE};
use std::io::{self, BufRead};

#[path = "support/fv07/custody.rs"]
mod custody;
#[path = "support/fv07/loss.rs"]
mod loss;
#[path = "support/fv07/risk.rs"]
mod risk;

fn mark(price: i128, index: i128) -> Snapshot {
    Snapshot {
        price: price * SCALE,
        index,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

fn u(x: i128) -> Result<u64> {
    x.try_into().map_err(|_| Error::Bounds)
}

fn main() {
    let group = std::env::args().nth(1).unwrap();
    for line in io::stdin().lock().lines() {
        let row: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        let out = match group.as_str() {
            "custody" => custody::run(&row),
            "risk" => risk::run(&row),
            "loss" => loss::run(&row),
            _ => panic!("unknown group"),
        };
        match out {
            Ok(plan) => println!(
                "{}",
                plan.iter()
                    .map(i128::to_string)
                    .collect::<Vec<_>>()
                    .join(" ")
            ),
            Err(_) => println!("reject"),
        }
    }
}
