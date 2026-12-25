use rivalt_v03_core::{
    funding::{impact_premium, BoundaryMark, Epoch, Index, Schedule},
    routing::{Publication, LOCAL_DEV_RELAXED},
};
use std::io::{self, BufRead};

fn main() {
    let f = LOCAL_DEV_RELAXED;
    let cfg = Schedule {
        seconds: 3600,
        max_hold: 60,
        grace: 120,
        boundary_age: f.oracle.seconds as u32,
        cap_bps: 100,
    };
    let price = 100_000_000;
    for line in io::stdin().lock().lines() {
        let input = line.unwrap();
        let mut fields = input.split_whitespace();
        let kind = fields.next().unwrap();
        let data: Vec<i64> = fields.map(|s| s.parse().unwrap()).collect();
        if kind == "clock" {
            let p = Publication {
                slot: 10000,
                time: 10000,
            };
            let now = Publication {
                slot: (10000 + data[0]) as u64,
                time: 10000 + data[1],
            };
            println!(
                "{} {} {}",
                p.within(now, f.oracle) as u8,
                p.within(now, f.quote) as u8,
                p.within(now, f.report) as u8
            );
            continue;
        }
        assert_eq!(kind, "epoch");
        let mut e = Epoch::empty(0, Index { epoch: 0, ticks: 0 }).unwrap();
        for pair in data[2..].chunks_exact(2) {
            let quote = price + i128::from(pair[1]) * 10000;
            let p = impact_premium(price, quote, quote, 2500).unwrap();
            e = e.sample(cfg, 0, e.sequence, pair[0], p).unwrap();
        }
        let boundary = (data[0] >= 0).then_some(BoundaryMark {
            price,
            published_at: data[0],
            accepted_at: data[1],
        });
        assert!(e.finalize(cfg, 0, 3599, boundary).is_err());
        let ok = e.finalize(cfg, 0, 3600, boundary).is_ok();
        assert_eq!(ok, e.finalize(cfg, 0, 3719, boundary).is_ok());
        let out = e.finalize(cfg, 0, 3720, boundary).unwrap();
        assert_eq!(out.next.index.ticks, out.increment.ticks);
        assert_eq!(out.next.index.epoch, 1);
        assert!(out.next.finalize(cfg, 0, 7320, None).is_err());
        let next = out.next.finalize(cfg, 1, 7320, None).unwrap();
        assert_eq!(next.next.index.ticks, out.next.index.ticks);
        println!(
            "{:?} {} {} {}",
            out.outcome,
            out.observed.covered_seconds,
            out.increment.ticks,
            if ok { 0 } else { 120 }
        );
    }
}
