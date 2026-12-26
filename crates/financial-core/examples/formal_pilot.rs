//! stdin adapter for formal/compare.py. Uses the real settlement functions.
use rivalt_v03_core::{settlement, Position, SCALE};
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let fields: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|v| v.parse().unwrap())
            .collect();
        match fields[..] {
            [0, s, d, n] => match settlement::move_funded(
                s.try_into().unwrap(),
                d.try_into().unwrap(),
                n.try_into().unwrap(),
            ) {
                Ok((a, b)) => println!("{a} {b}"),
                Err(_) => println!("reject"),
            },
            [1, q, c, p, r, m, flag] => {
                let position = Position {
                    trading: q * SCALE,
                    ..Position::default()
                };
                match settlement::fund(position, SCALE, 0, c, p, r, m, flag != 0) {
                    Ok(t) => println!(
                        "{} {} {} {} {} {} {} {}",
                        t.paid,
                        t.cash,
                        t.pool,
                        t.position.trading,
                        t.position.funding,
                        t.journal.claims,
                        t.journal.resources,
                        t.journal.adjustment
                    ),
                    Err(_) => println!("reject"),
                }
            }
            _ => panic!("invalid input"),
        }
    }
}
