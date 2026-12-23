//! Whole-atom host differential. Every input line is a synthetic book at one cutoff.
//! No account adapter, quote logic or altered release planner is linked.
use rivalt_v03_core::{
    adl, matched_fill,
    resolution::{DrawBudget, InsuranceBalances},
    risk::{portfolio, Snapshot},
    settlement::{collect_portfolio, route_fee},
    takeover::{value, Receiver},
    Position, SCALE as U,
};
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let mut field = line.split_whitespace().map(|w| w.parse::<i128>().unwrap());
        let mut get = || field.next().unwrap();
        let (n, lanes, price, index, room, reserved, limit, used, initial) = (
            get() as usize,
            get() as usize,
            get(),
            get(),
            get(),
            get(),
            get(),
            get(),
            get(),
        );
        let snap = Snapshot {
            price: price * U,
            index: index * U,
            maintenance_bps: 500,
            initial_bps: 1000,
        };
        let mut makers = vec![(Position::default(), 0); lanes];
        let mut rows = Vec::new();
        let mut fees = 0;
        for _ in 0..n {
            let (lane, q, entry, cash) = (get() as usize, get(), get(), get());
            let m = &mut makers[lane];
            let (p, next) = matched_fill(Position::default(), m.0, q, entry * U, 0).unwrap();
            *m = (next, m.1 + 80 * q.abs());
            let entry_snap = Snapshot {
                price: entry * U,
                index: 0,
                ..snap
            };
            assert!(portfolio(cash, 0, &[(14, p, entry_snap)])
                .unwrap()
                .admits(0)
                .unwrap());
            fees += route_fee(q.abs() * entry * U).unwrap();
            rows.push((p, cash));
        }
        assert!(field.next().is_none());
        rows.extend_from_slice(&makers);
        let (d, c) = rows[0];
        let backer = Receiver {
            position: Position::default(),
            committed_cash: 50 * d.q.abs(),
            reserved_cash: 0,
            max_base: d.q.abs(),
            reserved_base: if room == 0 { d.q.abs() } else { 0 },
            stress_atoms: 2,
        };
        let mut sums = [0; 7];
        for (i, &(p, cash)) in rows.iter().enumerate() {
            let h = portfolio(cash, 0, &[(14, p, snap)]).unwrap();
            let pnl = h.equity - cash * U;
            sums[0] += p.q;
            sums[1] += pnl;
            if i == 0 {
                sums[2] = (-h.equity).max(0);
            } else {
                assert!(h.surplus_bps > 0);
                if adl::full_pair(snap, d, c * U, p, 0).is_ok() {
                    sums[3] += 1;
                }
            }
            let (_, plan) = collect_portfolio(cash, 0, &[(14, p, snap)]).unwrap();
            sums[4] += plan[0].pool_subatoms;
            let f = portfolio(0, 0, &[(14, plan[0].position, snap)])
                .unwrap()
                .equity;
            sums[5] += f.max(0);
            sums[6] += f.min(0);
        }
        assert_eq!(sums[0], 0);
        assert_eq!(sums[1], 0);
        assert_eq!(sums[5] + sums[6], sums[4]);
        let balance = initial + fees / 4;
        let fund = InsuranceBalances {
            market: 14,
            custody_shard: 0,
            budget: DrawBudget {
                funding_epoch: 1,
                limit_atoms: limit,
                drawn_atoms: used,
            },
            insurance_tokens: balance,
            insurance_funded: balance,
            custody_tokens: rows.iter().map(|row| row.1).sum(),
            available_units: 0,
            refund_units: 0,
        };
        let cap = fund.drawable_atoms(1).unwrap();
        let draw = (sums[2] / U).min(cap);
        if draw > 0 {
            let (_, after, j) = fund.reserve(draw * U, 1).unwrap();
            assert_eq!(j.resources, draw * U);
            assert_eq!(after.drawable_atoms(1).unwrap(), cap - draw);
        }
        let take = value(14, snap, d, c, reserved, backer).is_ok();
        assert!([2, 4, 5, 6].iter().all(|&i| sums[i] % U == 0));
        println!(
            "{} {} {} {} {} {} {} {}",
            fees,
            sums[2] / U,
            sums[3],
            sums[4] / U,
            sums[5] / U,
            -sums[6] / U,
            draw,
            u8::from(take)
        );
    }
}
