//! Test adapter copied next to the pinned route_quality.rs. No network or transaction submission.
use maker_interface::canonical::{LiquidityShape, PriceRegion, MAX_REGIONS};
use maker_interface::QuoteError;
use rivalt_v03_clearing::selection::{select, Book, Refusal};
use rivalt_v03_core::risk::Snapshot;
use rivalt_v03_core::routing::{Candidate, Execution, Limits, Participant};
use rivalt_v03_core::{Position, SCALE};
use std::fs;
use std::io::Write;

#[test]
fn matched_books() {
    let data = fs::read_to_string(std::env::var("R08_IN").unwrap()).unwrap();
    let mut out =
        std::io::BufWriter::new(fs::File::create(std::env::var("R08_OUT").unwrap()).unwrap());
    for input in data.lines() {
        let x: Vec<u64> = input
            .split_whitespace()
            .map(|s| s.parse().unwrap())
            .collect();
        let ids: [Candidate; 3] = core::array::from_fn(|i| Candidate {
            id: i as u32 + 1,
            authority_epoch: 1,
            control_epoch: 1,
            shape_epoch: 1,
            depth_epoch: 1,
        });
        let shapes: [LiquidityShape; 3] = core::array::from_fn(|i| {
            let mut levels = [PriceRegion::default(); MAX_REGIONS];
            levels[0] = PriceRegion {
                end_lots: 16,
                offset: 0,
                slope: x[4 + i * 4],
            };
            LiquidityShape {
                mode: 1,
                ttl_slots: 10,
                skew_step: 1,
                long_cap: 16,
                short_cap: 16,
                bid_count: 1,
                ask_count: 1,
                bids: levels,
                asks: levels,
                ..Default::default()
            }
        });
        let books = core::array::from_fn(|i| Book {
            current: ids[i],
            shape: &shapes[i],
            anchor: x[3 + 4 * i],
            consumed: 0,
            live: x[6 + 4 * i] == 1,
        });
        let rows = [(
            0,
            Position::default(),
            Snapshot {
                price: 1000 * SCALE,
                index: 0,
                initial_bps: 1000,
                maintenance_bps: 500,
            },
        )];
        let trader = Participant {
            id: [0; 32],
            cash: 100000,
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            restricted_markets: &[],
            base_limit: 16,
            legs: &rows,
        };
        let makers = core::array::from_fn(|i| Participant {
            id: [1 + i as u8; 32],
            base_limit: x[5 + 4 * i],
            ..trader
        });
        let mut limits = Limits {
            candidates: ids,
            buy: x[0] == 1,
            quantity: x[1],
            all_in: x[2],
            max_fee: 8,
            execution: Execution::Best,
        };
        match select(0, 200, &limits, trader, makers, books) {
            Ok(r) => write!(out, "{}", r.allocation.all_in).unwrap(),
            Err(Refusal::NoFill) => write!(out, "0").unwrap(),
            Err(Refusal::Quote(QuoteError::SearchLimit)) => write!(out, "-1").unwrap(),
            Err(e) => panic!("{e:?} {input}"),
        };
        for lots in x[15..].chunks_exact(3) {
            limits.execution = Execution::Explicit(lots.try_into().unwrap());
            let result = select(0, 200, &limits, trader, makers, books);
            let all_in = match result {
                Ok(r) => r.allocation.all_in,
                Err(Refusal::Binding) => panic!("binding mismatch"),
                Err(_) => 0,
            };
            write!(out, " {all_in}").unwrap();
        }
        writeln!(out).unwrap();
    }
}
