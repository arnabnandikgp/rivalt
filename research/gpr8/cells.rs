//! Actual unmodified finance primitives, fed per-member reference books on stdin.
use rivalt_v03_core::{
    adl::full_pair,
    cohort::FundedCohort,
    default::{MarketPolicy, SettlementStatus},
    receipt::{Closure, FrozenMember, Generation},
    risk::Snapshot,
    takeover::Receiver,
    Position, SCALE as U,
};
use std::io::{self, BufRead};

fn mark(price: i128, index: i128) -> Snapshot {
    Snapshot {
        price: price * U,
        index: index * U,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

fn pairs() {
    let p = mark(55, 0);
    for n in [375i128, 1125] {
        let large = 5 * n / 3 + 2;
        let mut matched = 0;
        let mut gap = 0;
        for (q, c, count) in [(1, 23, n - 1), (2, 22, 1), (n, 30 * n, 1)] {
            let x = Position::default().fill(q, 88 * U, 0).unwrap();
            for opposite in [1, large] {
                let mut y = Position::default().fill(-opposite, 88 * U, 0).unwrap();
                if opposite == 1 {
                    y.trading = 24 * U;
                }
                let pair = full_pair(p, x, c * U, y, 0);
                if q == 1 && opposite == 1 {
                    let result = pair.unwrap();
                    assert_eq!(result.aggregate_notional, 65 * U);
                    assert_eq!(result.opposite_after.trading, 47 * U);
                    assert_eq!(result.pool_after, 23 * U);
                    matched = count.min(n / 3);
                    gap = matched * result.sacrificed_profit;
                } else {
                    assert!(pair.is_err());
                }
            }
        }
        assert_eq!(matched, n / 3);
        assert_eq!(gap, 10 * matched * U);
    }
}

fn main() {
    pairs();
    let mut it = io::stdin().lock().lines().map(|s| {
        s.unwrap()
            .split_whitespace()
            .map(|x| x.parse::<i128>().unwrap())
            .collect::<Vec<_>>()
    });
    let mut total = 0;
    while let Some(header) = it.next() {
        let [market, price, index, entry, lots, loss, groups]: [i128; 7] =
            header.try_into().unwrap();
        let snap = mark(price, index);
        let policy = MarketPolicy {
            market: market as u32,
            status: SettlementStatus::Normal,
            epoch: 1,
            revision: 2,
        };
        let mut dest = Receiver {
            position: Position::default(),
            committed_cash: lots * 10,
            reserved_cash: 0,
            max_base: lots,
            reserved_base: 0,
            stress_atoms: 0,
        };
        let mut remaining = loss;
        let mut settlement = 0;
        for _ in 0..groups {
            let row = it.next().unwrap();
            let (shard, n, d) = (row[0], row[1], row[2]);
            let mut cell = FundedCohort {
                generation: 2,
                ..Default::default()
            };
            let short = entry < price;
            let origin = Generation {
                market: policy.market,
                custody_shard: 0,
                risk_shard: shard as u16,
                short,
                page: 0,
                offset: ((price + if short { -15 } else { 5 }) / 10) as u8,
                incarnation: 1,
                generation: 2,
            };
            let mut members = vec![];
            for r in row[3..].chunks_exact(2) {
                let p = Position::default().fill(r[0], entry * U, 0).unwrap();
                let cash = r[1] * U;
                cell.members += 1;
                cell.q += p.q;
                cell.cash += cash as u128;
                cell.w += p.basis - cash;
                members.push(Some(FrozenMember {
                    origin,
                    position: p,
                    funded_units: cash,
                    reserved_atoms: 0,
                }));
            }
            assert_eq!(n, i128::from(cell.members));
            let plan = |receiver, cover| {
                Closure::plan(
                    origin,
                    10 * U,
                    cell,
                    snap,
                    policy,
                    receiver,
                    0,
                    settlement,
                    cover,
                )
            };
            assert!(plan(dest, d - 1).is_err());
            let mut tight = dest;
            tight.reserved_base = lots - (dest.position.q + cell.q).abs() + 1;
            assert!(plan(tight, remaining).is_err());
            let (mut closed, j) = plan(dest, remaining).unwrap();
            assert_eq!(
                (j.claims, j.resources, j.adjustment),
                (cell.cash as i128, cell.cash as i128 + d * U, d * U)
            );
            assert_eq!(closed.receipt.reserves().draw_atoms, d);
            assert_eq!(closed.receiver_after.q - dest.position.q, cell.q);
            dest.position = closed.receiver_after;
            remaining -= d;
            settlement += j.resources;
            let mut written = 0;
            for member in members.iter_mut().rev() {
                let (residual, post) = closed.materialize(member).unwrap();
                assert_eq!(
                    (residual, post.resources, post.claims + post.adjustment),
                    (0, 0, 0)
                );
                written += post.claims;
                let before = closed;
                assert!(closed.materialize(member).is_err());
                assert_eq!(closed, before);
                total += 1;
            }
            assert_eq!(written, d * U);
            closed.receipt.finalize(0).unwrap();
        }
        assert_eq!((dest.position.q.abs(), remaining), (lots, 0));
    }
    println!("{total}");
}
