//! Host-only comparison surface. Values use decimal integers on stdin/stdout.
use rivalt_v03_core::funding::{epoch_increment, impact_from_gross, impact_premium, Accumulation};
use std::io::{self, BufRead};
fn main() {
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let (op, fields) = line.split_once(' ').unwrap();
        let values: Vec<i128> = fields
            .split_whitespace()
            .map(|v| v.parse().unwrap())
            .collect();
        match (op, values.as_slice()) {
            ("gross", &[oracle, lots, bid, ask, limit]) => {
                match impact_from_gross(oracle, lots, bid, ask, limit.try_into().unwrap()) {
                    Ok(p) => println!("{} {} {}", p.rate, p.remainder, p.denominator),
                    Err(_) => println!("reject"),
                }
            }
            ("epoch", &[price, sum, covered, seconds, cap]) => match epoch_increment(
                price,
                Accumulation {
                    weighted_rate: sum,
                    covered_seconds: covered.try_into().unwrap(),
                },
                seconds.try_into().unwrap(),
                cap.try_into().unwrap(),
            ) {
                Ok(d) => println!("{} {} {}", d.ticks, d.remainder, d.denominator),
                Err(_) => println!("reject"),
            },
            ("premium", &[p, b, a, limit]) => {
                match impact_premium(p, b, a, limit.try_into().unwrap()) {
                    Ok(v) => println!("{} {}", v.rate, v.remainder),
                    Err(_) => println!("reject"),
                }
            }
            _ => panic!("invalid vector"),
        }
    }
}
