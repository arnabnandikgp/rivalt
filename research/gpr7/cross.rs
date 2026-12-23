//! Release finance as an independent comparator for the Python wallet projection.
use rivalt_v03_core::{
    risk::{portfolio, Snapshot},
    settlement::collect_portfolio,
    Position, SCALE as U,
};
use std::io::{self, BufRead, Write};

fn main() {
    let mut out = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let x: Vec<i128> = line
            .split_whitespace()
            .map(|s| s.parse().unwrap())
            .collect();
        assert_eq!(x.len(), 14);
        let (c, reserved) = (x[0], x[1]);
        let mut rows = Vec::new();
        for (i, t) in x[2..].chunks_exact(4).enumerate() {
            let p = Position::default().fill(t[0], t[1] * U, 0).unwrap();
            rows.push((
                i as u32,
                p,
                Snapshot {
                    price: t[2] * U,
                    index: t[3] * U,
                    maintenance_bps: 500,
                    initial_bps: 1000,
                },
            ));
        }
        let before = portfolio(c, reserved, &rows).unwrap();
        let (cash, plan) = collect_portfolio(c, reserved, &rows).unwrap();
        write!(out, "{cash}").unwrap();
        for (i, step) in plan.iter().enumerate() {
            assert_eq!(step.market, i as u32);
            assert_eq!(step.dust_subatoms, 0);
            let p = step.position;
            assert_eq!(p.q, rows[i].1.q);
            for value in [
                step.pool_subatoms,
                p.basis,
                p.checkpoint,
                p.trading,
                p.funding,
            ] {
                assert_eq!(value % U, 0);
                write!(out, " {}", value / U).unwrap();
            }
            rows[i].1 = p;
        }
        let after = portfolio(cash, reserved, &rows).unwrap();
        assert_eq!(before.equity, after.equity);
        assert_eq!(before.surplus_bps, after.surplus_bps);
        let (again, repeat) = collect_portfolio(cash, reserved, &rows).unwrap();
        assert!(again == cash && repeat.iter().all(|p| p.pool_subatoms == 0));
        writeln!(out, " {} {}", after.equity / U, after.surplus_bps / U).unwrap();
    }
}
