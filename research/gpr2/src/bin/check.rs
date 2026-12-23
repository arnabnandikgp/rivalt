//! Host driver for Python's independent integer and rational vectors.
use rivalt_gpr2_lab::{denominator, pro_rata};
use rivalt_v03_core::{
    risk::{portfolio, Snapshot},
    settlement::collect_portfolio,
    Position, SCALE as U,
};
use std::io::{self, BufRead};
fn main() {
    for line in io::stdin().lock().lines() {
        let v: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        match *v.as_slice() {
            [0, x, s, g] => println!("{}", pro_rata(x as u128, s as u128, g as u128).unwrap()),
            [1, s, d, x] => println!("{}", denominator(s, d, x, 0).unwrap()),
            [2, c, a, b] => {
                let snap = Snapshot {
                    price: 100 * U,
                    index: 0,
                    maintenance_bps: 500,
                    initial_bps: 1000,
                };
                let mut rows = [
                    (0, Position::default(), snap),
                    (1, Position::default(), snap),
                ];
                rows[0].1.trading = -a;
                rows[1].1.trading = -b;
                let (cash, p) = collect_portfolio(c, 0, &rows).unwrap();
                println!(
                    "{} {} {} {} {} {}",
                    cash,
                    p[0].pool_subatoms,
                    p[1].pool_subatoms,
                    p[0].dust_subatoms + p[1].dust_subatoms,
                    p[0].position.trading,
                    p[1].position.trading
                );
            }
            [3, c, basis, price, claim] => {
                let snap = Snapshot {
                    price,
                    index: 0,
                    maintenance_bps: 500,
                    initial_bps: 1000,
                };
                let x = portfolio(
                    c,
                    0,
                    &[
                        (
                            0,
                            Position {
                                q: 1,
                                basis,
                                ..Default::default()
                            },
                            snap,
                        ),
                        (
                            1,
                            Position {
                                trading: claim,
                                ..Default::default()
                            },
                            snap,
                        ),
                    ],
                )
                .unwrap();
                println!("{} {} {}", x.equity, x.surplus_bps, x.eligible);
            }
            [4, c, q, b, j, t, h, p, f] => {
                let r = Position {
                    q,
                    basis: b,
                    checkpoint: j,
                    trading: t,
                    funding: h,
                }
                .prepare(p, f)
                .unwrap();
                let u = r.open(p).unwrap();
                let debit = c.min((-(r.trading + r.funding)).max(0));
                let rem = r.trading + r.funding + debit;
                println!(
                    "{} {} {} {}",
                    debit,
                    (-(rem + u)).max(0),
                    rem.max(0),
                    (u + rem.min(0)).max(0)
                );
            }
            _ => panic!("unsupported vector"),
        }
    }
}
