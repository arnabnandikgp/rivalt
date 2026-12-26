//! Host-only FV07E adapter. The inputs are generated in formal/cases/routing.py.
use maker_interface::canonical::{LiquidityShape, PriceRegion, MAX_REGIONS};
use rivalt_v03_clearing::selection::{select, Book, Refusal};
use rivalt_v03_core::{
    risk::Snapshot,
    routing::{
        check_winning_pages, destination, plan_route, Candidate, Execution, Limits, Participant,
        Quote,
    },
    Error, Position, SCALE,
};
use std::io::{self, BufRead};

enum Decision {
    SearchLimit(Option<[i128; 9]>),
    Refused,
    Fill([i128; 9]),
}

fn run(row: [u64; 12]) -> Decision {
    let [kind, buy, cash, capital, state, a, b, c, second, all_in, max_fee, missing] = row;
    let mut levels = [PriceRegion::default(); MAX_REGIONS];
    levels[0].end_lots = 2;
    let shape = LiquidityShape {
        mode: 1,
        ttl_slots: 10,
        skew_step: 1,
        long_cap: 2,
        short_cap: 2,
        bid_count: 1,
        ask_count: 1,
        bids: levels,
        asks: levels,
        ..Default::default()
    };
    let candidates = [1, 2, 3].map(|id| Candidate {
        id,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    });
    let limits = Limits {
        candidates,
        buy: buy == 1,
        quantity: 2,
        all_in,
        max_fee,
        execution: if kind == 0 {
            Execution::Best
        } else {
            Execution::Explicit([1, 1, 0])
        },
    };
    let rows = [(
        1,
        Position::default(),
        Snapshot {
            price: 2500 * SCALE,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        },
    )];
    let user = |id: u8, cash| Participant {
        id: [id; 32],
        cash,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        base_limit: 2,
        restricted_markets: &[],
        legs: &rows,
    };
    let trader = user(0, cash);
    let makers = [user(1, capital), user(2, second), user(3, 555)];
    let mut books = core::array::from_fn(|i| Book {
        current: candidates[i],
        shape: &shape,
        anchor: [a, b, c][i],
        consumed: 0,
        live: true,
    });
    match state {
        0 => (),
        1 => books[0].live = false,
        2 => books[0].current.depth_epoch += 1,
        _ => panic!("bad state"),
    }
    let evaluate = |order: &Limits| match select(1, 100, order, trader, makers, books) {
        Ok(s) => Ok(Some(s)),
        Err(Refusal::Quote(maker_interface::QuoteError::SearchLimit)) => Err(()),
        Err(
            Refusal::NoFill
            | Refusal::Finance(Error::Minimum | Error::Debt | Error::Bounds | Error::Restricted),
        ) => Ok(None),
        Err(e) => panic!("unexpected selector error {e:?}"),
    };
    let (selected, limited) = match evaluate(&limits) {
        Ok(Some(s)) => (s, false),
        Ok(None) => return Decision::Refused,
        Err(()) => {
            // Diagnostic only. Preserve the refusal and separately compare the
            // unlimited optimum via explicit orders with the same books and limits.
            assert!(matches!(limits.execution, Execution::Best));
            let best = [
                [2, 0, 0],
                [0, 2, 0],
                [0, 0, 2],
                [1, 1, 0],
                [1, 0, 1],
                [0, 1, 1],
            ]
            .into_iter()
            .filter_map(|lots| {
                evaluate(&Limits {
                    execution: Execution::Explicit(lots),
                    ..limits
                })
                .unwrap()
            })
            .reduce(|a, b| {
                if a.allocation.better(b.allocation, u8::from(!limits.buy)) {
                    a
                } else {
                    b
                }
            });
            match best {
                Some(s) => (s, true),
                None => return Decision::SearchLimit(None),
            }
        }
    };
    let w = selected.allocation;
    let fills = selected.fills;
    // Compare all participant states and health, including cached Best admission.
    let quotes = core::array::from_fn(|i| Quote {
        candidate: books[i].current,
        live: books[i].live,
        lots: w.lots[i],
        gross_atoms: w.amounts[i],
    });
    let plain = plan_route(1, 100, &limits, quotes, trader, makers).unwrap();
    assert_eq!(fills.totals, plain.totals);
    assert_eq!(fills.trader, plain.trader);
    assert_eq!(fills.makers, plain.makers);
    let t = fills.trader;
    let mut pages = vec![destination(1, 0, SCALE, t.position, t.cash.into()).unwrap()];
    let mut q = t.position.q;
    let mut basis = t.position.basis;
    for (i, fill) in fills.makers.iter().enumerate() {
        assert_eq!(fill.is_some(), w.lots[i] != 0);
        if let Some(m) = fill {
            q += m.position.q;
            basis += m.position.basis;
            assert_eq!(m.cash, makers[i].cash);
            pages.push(destination(1, (i + 1) as u16, SCALE, m.position, m.cash.into()).unwrap());
        }
    }
    assert_eq!((q, basis, t.cash + w.fee), (0, 0, cash));
    let provided: Vec<_> = pages
        .iter()
        .flatten()
        .copied()
        .filter(|p| missing == 0 || p.shard != 1)
        .collect();
    if check_winning_pages(&pages, &provided).is_err() {
        return if limited {
            Decision::SearchLimit(None)
        } else {
            Decision::Refused
        };
    }
    let [x, y, z] = w.lots;
    assert_eq!(t.position.basis % SCALE, 0);
    let values = [
        x.into(),
        y.into(),
        z.into(),
        w.gross.into(),
        w.fee.into(),
        w.all_in.into(),
        t.cash.into(),
        t.position.q,
        t.position.basis / SCALE,
    ];
    if limited {
        Decision::SearchLimit(Some(values))
    } else {
        Decision::Fill(values)
    }
}

fn main() {
    for line in io::stdin().lock().lines() {
        let row: Vec<u64> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        match run(row.try_into().unwrap()) {
            Decision::SearchLimit(None) => println!("-1"),
            Decision::SearchLimit(Some(v)) => println!("-1 {}", v.map(|n| n.to_string()).join(" ")),
            Decision::Fill(v) => println!("{}", v.map(|n| n.to_string()).join(" ")),
            Decision::Refused => println!("reject"),
        }
    }
}
