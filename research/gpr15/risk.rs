//! Compare effective-row readouts with Rivalt's unmodified unified core.
use rivalt_v03_core::{
    risk::{portfolio_funded, FundedContribution, Snapshot},
    Position, SCALE,
};
use std::io::{self, BufRead};
fn main() {
    let mut count = 0;
    let mut ticks = 0;
    let mut paired = 0;
    for l in io::stdin().lock().lines() {
        let a: Vec<i128> = l
            .unwrap()
            .split_whitespace()
            .map(|s| s.parse().unwrap())
            .collect();
        let mut legs = vec![];
        let mut last_tick = i128::MIN;
        for (i, w) in a[2..a.len() - 5].chunks_exact(7).enumerate() {
            let p = Position {
                q: w[0],
                basis: w[1],
                trading: w[2],
                funding: w[3],
                checkpoint: w[4],
            };
            let m = Snapshot {
                price: w[5],
                index: w[6],
                maintenance_bps: 500,
                initial_bps: 1000,
            };
            if i == 0 && p.q != 0 {
                let x = FundedContribution::from_funded(p, a[0]).unwrap();
                last_tick = x.tick(SCALE).unwrap().0;
                assert_eq!(
                    x.surplus_bps(m).unwrap(),
                    portfolio_funded(a[0], 0, &[(0, p, m)]).unwrap().surplus_bps
                );
                ticks += 1;
            }
            legs.push((i as u32, p, m));
        }
        if legs.len() > 1 {
            paired += 1;
        }
        let h = portfolio_funded(a[0], a[1], &legs).unwrap();
        assert_eq!(
            a[a.len() - 5..],
            [
                h.equity,
                h.surplus_bps,
                h.eligible,
                h.initial_atoms,
                last_tick
            ]
        );
        assert_eq!(
            h.admits(0).unwrap(),
            a[a.len() - 3] >= a[a.len() - 2] * SCALE
        );
        count += 1;
    }
    println!("{{\"portfolios\":{count},\"two_markets\":{paired},\"ticks\":{ticks}}}");
}
