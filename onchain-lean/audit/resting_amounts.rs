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

fn portfolio(line: &str, preview: bool) {
    use rivalt_v03_core::{
        intents::Placement, risk::Snapshot, routing::Participant, Position, PRICE_QUANTUM,
    };
    let input: Vec<i128> = line
        .split_whitespace()
        .map(|x| x.parse().unwrap())
        .collect();
    let [cash, fraction, held, signed_lots, limit, fee, restricted, reduce, target] =
        <[i128; 9]>::try_from(&input[..9]).unwrap();
    let word = |n| u64::try_from(n).unwrap();
    assert_eq!((input.len() - 9) % 8, 0);
    let legs: Vec<_> = input[9..]
        .chunks_exact(8)
        .enumerate()
        .map(|(i, row)| {
            let [q, basis, trading, funding, checkpoint, mark, index, initial_bps] =
                <[i128; 8]>::try_from(row).unwrap();
            (
                (i + 1) as u32,
                Position {
                    q,
                    basis,
                    trading,
                    funding,
                    checkpoint,
                },
                Snapshot {
                    price: mark * PRICE_QUANTUM,
                    index,
                    maintenance_bps: 0,
                    initial_bps,
                },
            )
        })
        .collect();
    let trader = Participant {
        id: [1; 32],
        cash: word(cash),
        funded_fraction: word(fraction),
        reserved: word(held),
        extra_risk_reservation: 0,
        base_limit: 0,
        restricted_markets: if restricted == 1 { &[1] } else { &[] },
        legs: &legs,
    };
    let order = Placement {
        market: u32::try_from(target + 1).unwrap(),
        signed_lots,
        limit_price: limit * PRICE_QUANTUM,
        max_fee: word(fee),
        reduce_only: reduce == 1,
    };
    if preview {
        let (_, position, snapshot) = legs[usize::try_from(target).unwrap()];
        match position.fill(signed_lots, order.limit_price, snapshot.index) {
            Ok(p) => print!(
                "{} {} {} {} {} ",
                p.q, p.basis, p.trading, p.funding, p.checkpoint
            ),
            Err(_) => print!("invalid "),
        }
    }
    match order.reserve(trader, 1) {
        Ok((order, total)) => println!("{} {}", order.risk_atoms, total),
        Err(_) => println!("refuse"),
    }
}

fn route(line: &str) {
    use rivalt_v03_core::routing::{Domain, OrderGuard, OrderKind, Publication};
    let mut row = line.split_whitespace().map(|x| x.parse::<u64>().unwrap());
    let _packed = row.next().unwrap();
    let now = Publication {
        slot: row.next().unwrap(),
        time: row.next().unwrap() as i64,
    };
    let generation = row.next().unwrap();
    let buf: Vec<u8> = row.map(|x| u8::try_from(x).unwrap()).collect();
    let half = |p| u16::from_le_bytes(buf[p..p + 2].try_into().unwrap());
    let word = |p| u64::from_le_bytes(buf[p..p + 8].try_into().unwrap());
    let expected = Domain {
        genesis: buf[42..74].try_into().unwrap(),
        clearing: [1; 32],
        collateral_domain: [2; 32],
        signature_version: half(74),
        kind: if buf[672 + 8] == 1 {
            OrderKind::Explicit
        } else {
            OrderKind::Best
        },
    };
    let guard = OrderGuard {
        domain: Domain {
            genesis: buf[700..732].try_into().unwrap(),
            signature_version: half(672 + 61),
            ..expected
        },
        sequence: word(672 + 100),
        generation: word(672 + 108),
        nonce: word(672 + 116),
        expiry_slot: word(672 + 124),
        expiry_time: word(672 + 132) as i64,
    };
    let oracle = Publication {
        slot: word(428 + 119),
        time: word(428 + 127) as i64,
    };
    let valid = guard
        .verify(
            expected,
            word(304 + 108),
            generation,
            word(304 + 116),
            now,
            oracle,
            word(428 + 205) as i64,
        )
        .is_ok();
    println!("{}", u8::from(valid));
}

fn main() {
    let mode = std::env::args().nth(1);
    let placing = mode.as_deref() == Some("place");
    for line in io::stdin().lock().lines() {
        if matches!(mode.as_deref(), Some("portfolio" | "preview")) {
            portfolio(&line.unwrap(), mode.as_deref() == Some("preview"));
            continue;
        }
        if mode.as_deref() == Some("route") {
            route(&line.unwrap());
            continue;
        }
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
