use r02_admission::{hard_domain, Portfolio};
use r02_routing::{authoritative, fee, winner, Leg, Spec, STRESS};
use rivalt_v03_core::routing::Fill;
use std::io::{self, BufRead, Write};
fn spec(s: &str) -> Spec {
    Spec(
        s.split(',')
            .map(|x| x.parse().unwrap())
            .collect::<Vec<_>>()
            .try_into()
            .unwrap(),
    )
}
fn fields(f: Fill) -> String {
    let p = f.position;
    [
        f.cash.into(),
        p.q,
        p.basis,
        p.checkpoint,
        p.trading,
        p.funding,
        f.before.equity,
        f.before.surplus_bps,
        f.before.eligible,
        f.before.initial_atoms,
        f.after.equity,
        f.after.surplus_bps,
        f.after.eligible,
        f.after.initial_atoms,
    ]
    .map(|x| x.to_string())
    .join(",")
}
fn main() {
    let mut out = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let mut input = line.split_whitespace();
        let op = input.next().unwrap();
        if op == "D" {
            use rivalt_v03_core::{
                risk::FundedContribution,
                routing::{check_winning_pages, PageId},
                Position, SCALE,
            };
            let mut names = Vec::new();
            let mut required = Vec::new();
            for item in input {
                let v: Vec<i128> = item.split(',').map(|s| s.parse().unwrap()).collect();
                let p = Position {
                    q: v[2],
                    basis: v[3],
                    checkpoint: v[4],
                    trading: v[5],
                    funding: v[6],
                };
                if p.q == 0 {
                    names.push("-".to_owned());
                    continue;
                }
                let (_, page, _) =
                    FundedContribution::from_funded(p, v[7] * SCALE + v[1] * SCALE / 100)
                        .unwrap()
                        .tick(10 * SCALE)
                        .unwrap();
                let key = PageId {
                    market: 0,
                    shard: (v[0] % 32) as u16,
                    short: p.q < 0,
                    page: page.try_into().unwrap(),
                };
                names.push(format!(
                    "{}:{}:{}",
                    key.shard,
                    u8::from(key.short),
                    key.page
                ));
                if !required.contains(&Some(key)) {
                    required.push(Some(key));
                }
            }
            let provided: Vec<_> = required.iter().flatten().copied().collect();
            check_winning_pages(&required, &provided).unwrap();
            if !required.is_empty() {
                assert!(check_winning_pages(&required, &provided[1..]).is_err());
            }
            writeln!(out, "{}", names.join(" ")).unwrap();
            out.flush().unwrap();
            continue;
        }
        let buy = input.next() == Some("1");
        let q: u64 = input.next().unwrap().parse().unwrap();
        let s = spec(input.next().unwrap());
        let rows = s.rows();
        let p = s.party(0, &rows);
        if op == "P" || op == "T" {
            let maker = op == "P";
            let cache = Portfolio::prepare(p, 0).unwrap();
            let mut flags = String::new();
            for raw in input {
                let (z, g) = raw.split_once(':').unwrap();
                let z: u64 = z.parse().unwrap();
                let g: u64 = g.parse().unwrap();
                let d = i128::from(z) * if buy != maker { 1 } else { -1 };
                let a = cache.plan(
                    d,
                    g,
                    if maker { 0 } else { fee(g) },
                    if maker { STRESS } else { 0 },
                );
                let full = authoritative(p, maker, buy, z, g);
                assert_eq!(a, full);
                if maker && a.is_ok() {
                    assert!(hard_domain(
                        rows[0].1.q,
                        p.base_limit,
                        buy,
                        !p.restricted_markets.is_empty(),
                        q
                    )
                    .is_some_and(|(lo, hi)| (lo..=hi).contains(&z)));
                }
                flags.push(if a.is_ok() { '1' } else { '0' });
            }
            writeln!(out, "{flags}").unwrap();
        } else {
            assert_eq!(op, "W");
            let cap: u64 = input.next().unwrap().parse().unwrap();
            let bound: u64 = input.next().unwrap().parse().unwrap();
            let mut specs = vec![];
            let mut legs = vec![];
            for item in input {
                let (key, account) = item.split_once('/').unwrap();
                let v: Vec<u64> = key.split(':').map(|s| s.parse().unwrap()).collect();
                legs.push(Leg {
                    id: v[0] as u8,
                    lots: v[1],
                    gross: v[2],
                });
                specs.push(spec(account));
            }
            let positions: Vec<_> = specs.iter().map(|s| s.rows()).collect();
            let makers: Vec<_> = specs
                .iter()
                .zip(&positions)
                .zip(&legs)
                .map(|((s, r), l)| s.party(l.id, r))
                .collect();
            match winner(buy, q, cap, bound, p, &makers, &legs) {
                Ok((t, ms)) => writeln!(
                    out,
                    "{}",
                    std::iter::once(t)
                        .chain(ms)
                        .map(fields)
                        .collect::<Vec<_>>()
                        .join(" ")
                )
                .unwrap(),
                Err(e) => writeln!(out, "ERR {e:?}").unwrap(),
            }
        }
        out.flush().unwrap();
    }
}
