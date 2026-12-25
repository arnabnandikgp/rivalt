//! Differential-test adapter. The map stands in for canonical slot preimages.
//! Input is a deterministic stream of slot replacements. No chain or wallet.
use rivalt_v03_core::obligations::{observe, Contribution, Layout, Shard, SlotState};
use rivalt_v03_core::{Position, PRICE_QUANTUM};
use std::collections::BTreeMap;
use std::io::{self, BufRead};

fn main() {
    let mut layout = Layout {
        market: 1,
        shards: 0,
    };
    let mut shards = Vec::new();
    let mut members = BTreeMap::new();
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let mut parts = line.split_whitespace();
        let op = parts.next().unwrap();
        let args: Vec<i128> = parts.map(|s| s.parse().unwrap()).collect();
        match (op, args.as_slice()) {
            ("init", &[n]) => {
                layout.shards = n.try_into().unwrap();
                shards = (0..layout.shards)
                    .map(|i| Shard::empty(layout, i).unwrap())
                    .collect();
                members.clear();
            }
            ("read", &[]) => {
                let t = observe(layout, &shards).unwrap();
                println!(
                    "{} {} {} {} {} {} {} {}",
                    t.open,
                    t.encumbered,
                    t.cross,
                    t.fractional,
                    t.receipts,
                    t.credit_units,
                    t.debt_units,
                    shards.iter().map(Shard::sequence).sum::<u64>()
                );
            }
            _ => {
                let id = args[0];
                let shard = &mut shards[usize::try_from(id).unwrap() % usize::from(layout.shards)];
                let next = match (op, args.as_slice()) {
                    ("remove", &[_]) => Contribution::EMPTY,
                    ("receipt", &[_]) => Contribution::RECEIPT,
                    (
                        "slot",
                        &[_, q, basis, checkpoint, trading, funding, fraction, reserved, orders, cross],
                    ) => Contribution::slot(SlotState {
                        position: Position {
                            q,
                            basis: basis * PRICE_QUANTUM,
                            checkpoint: checkpoint * PRICE_QUANTUM,
                            trading: trading * PRICE_QUANTUM,
                            funding: funding * PRICE_QUANTUM,
                        },
                        funded_fraction: fraction * PRICE_QUANTUM,
                        reserved_atoms: reserved,
                        orders: orders.try_into().unwrap(),
                        cross: cross != 0,
                    })
                    .unwrap(),
                    _ => panic!("invalid replay operation"),
                };
                let previous = members.remove(&id).unwrap_or(Contribution::EMPTY);
                *shard = shard.replace(shard.sequence(), previous, next).unwrap();
                if next != Contribution::EMPTY {
                    members.insert(id, next);
                }
            }
        }
    }
}
