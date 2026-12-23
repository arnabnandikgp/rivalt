//! Release control. Each record requests one or two actual collections.
//! Print all state fields, so equal totals can't hide a wrong owner or basis.
use rivalt_v03_core::{settlement::collect, Position, SCALE as U};
use std::io::{self, BufRead, Write};

fn main() {
    let mut out = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let fields: Vec<i128> = line
            .split_whitespace()
            .map(|s| s.parse().unwrap())
            .collect();
        assert!(matches!(fields.len(), 6 | 8));
        let (q, entry, mut c, reserved) = (fields[0], fields[1], fields[2], fields[3]);
        let mut p = if q == 0 {
            Position::default()
        } else {
            Position::default().fill(q, entry * U, 0).unwrap()
        };
        let mut pool = 0;
        for snap in fields[4..].chunks_exact(2) {
            let (mark, index) = (snap[0] * U, snap[1] * U);
            let before = p;
            let t = collect(p, mark, index, c, reserved, pool).unwrap();
            assert_eq!(
                (t.journal.claims, t.journal.resources, t.journal.adjustment),
                (-t.paid * U, -t.paid * U, 0)
            );
            let w = |x: Position, a: i128| x.basis - x.trading - x.funding - x.checkpoint - a * U;
            p = t.position;
            assert_eq!(w(before, c), w(p, t.cash));
            assert_eq!((p.q, t.cash + t.pool), (q, c + pool));
            c = t.cash;
            pool = t.pool;
        }
        let units = [p.basis, p.checkpoint, p.trading, p.funding];
        assert!(units.iter().all(|v| v % U == 0));
        writeln!(
            out,
            "{} {} {} {} {} {}",
            c,
            pool,
            p.basis / U,
            p.checkpoint / U,
            p.trading / U,
            p.funding / U
        )
        .unwrap();
    }
}
