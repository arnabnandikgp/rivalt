//! Host-only comparison for the full sorted withdrawal planner.
use rivalt_v03_core::{risk::Snapshot, withdrawal, Position};
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let input: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        let [cash, held, amount, fields @ ..] = input.as_slice() else {
            panic!("missing cash header")
        };
        assert_eq!(fields.len() % 10, 0);
        let rows: Vec<_> = fields
            .chunks_exact(10)
            .map(|r| {
                (
                    u32::try_from(r[0]).unwrap(),
                    Position {
                        q: r[1],
                        basis: r[2],
                        trading: r[3],
                        funding: r[4],
                        checkpoint: r[5],
                    },
                    Snapshot {
                        price: r[6],
                        index: r[7],
                        initial_bps: r[8],
                        maintenance_bps: r[9],
                    },
                )
            })
            .collect();
        match withdrawal::plan(*cash, *held, *amount, &rows) {
            Err(_) => println!("reject"),
            Ok(p) => {
                let mut out = vec![p.available_cash];
                for c in p.collections {
                    let v = c.position;
                    out.extend([
                        c.market.into(),
                        v.q,
                        v.basis,
                        v.trading,
                        v.funding,
                        v.checkpoint,
                        c.atoms,
                        c.pool_subatoms,
                        c.dust_subatoms,
                    ]);
                }
                println!(
                    "{}",
                    out.iter()
                        .map(i128::to_string)
                        .collect::<Vec<_>>()
                        .join(" ")
                );
            }
        }
    }
}
