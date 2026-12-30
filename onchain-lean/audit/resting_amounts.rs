//! Unsigned arithmetic control for the pinned unified financial core.
use rivalt_v03_core::intents::{Order, Status};
use std::io::{self, BufRead};

fn price(line: &str) {
    use rivalt_v03_core::{
        intents::Placement, risk::Snapshot, routing::Participant, Position, PRICE_QUANTUM,
    };
    let row: Vec<i128> = line
        .split_whitespace()
        .map(|x| x.parse().unwrap())
        .collect();
    let [cash, frac, reserved, q, entry, trading, mark, signed_lots, limit, fee, generation, initial_bps, restricted, reduce, other, price, loss] =
        <[i128; 17]>::try_from(row).unwrap();
    let word = |n| u64::try_from(n).unwrap();
    let snapshot = Snapshot {
        price: mark * PRICE_QUANTUM,
        index: 0,
        maintenance_bps: 0,
        initial_bps,
    };
    let leg = |q, entry, trading| Position {
        q,
        basis: q * entry * PRICE_QUANTUM,
        trading,
        ..Default::default()
    };
    let rows = [
        (1, leg(q, entry, trading), snapshot),
        (
            2,
            leg(other, price, -loss),
            Snapshot {
                price: price * PRICE_QUANTUM,
                initial_bps: 1375,
                ..snapshot
            },
        ),
    ];
    let trader = Participant {
        id: [1; 32],
        cash: word(cash),
        funded_fraction: word(frac),
        reserved: word(reserved),
        extra_risk_reservation: 0,
        base_limit: 0,
        restricted_markets: if restricted == 1 { &[2] } else { &[] },
        legs: &rows,
    };
    let order = Placement {
        market: 1,
        signed_lots,
        limit_price: limit * PRICE_QUANTUM,
        max_fee: word(fee),
        reduce_only: reduce == 1,
    };
    match order.reserve(trader, word(generation)) {
        Ok((o, total)) => println!("{} {}", o.risk_atoms, total),
        Err(_) => println!("refuse"),
    }
}

fn main() {
    let placing = std::env::args().nth(1).as_deref() == Some("place");
    for line in io::stdin().lock().lines() {
        if placing {
            price(&line.unwrap());
            continue;
        }
        let row: Vec<u64> = line
            .unwrap()
            .split_whitespace()
            .map(|word| word.parse().unwrap())
            .collect();
        let [cancel, generation, current, revision, expected, placed_lots, placed_risk_atoms, remaining, risk_atoms, fee_left, qty, charge, total, partial] =
            <[u64; 14]>::try_from(row).unwrap();
        let order = Order {
            revision,
            generation,
            placed_lots,
            placed_risk_atoms,
            remaining,
            risk_atoms,
            fee_left,
            status: Status::Open,
        };
        let result = if cancel == 1 {
            order.cancel(expected, total, false)
        } else {
            order.fill(expected, current, qty, charge, total, partial == 1)
        };
        match result {
            Ok((o, reserved)) => println!(
                "{} {} {} {} {}",
                o.revision, o.remaining, o.risk_atoms, o.fee_left, reserved
            ),
            Err(_) => println!("refuse"),
        }
    }
}
