use super::{hard_domain, Evaluator, Portfolio, Row};
use crate::{
    risk::Snapshot,
    routing::{plan_route, Candidate, Execution, Fill, Fills, Limits, Participant, Quote},
    Error, Position, MAX_CASH, MAX_COEFFICIENT, MAX_LOTS, MAX_PRICE, PRICE_QUANTUM, SCALE,
};
fn net(p: Position, m: Snapshot) -> i128 {
    p.q * m.price - p.basis + p.trading + p.funding + p.checkpoint - p.q * m.index
}
pub fn candidate(id: u32) -> Candidate {
    Candidate {
        id,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    }
}
pub fn conserve<const N: usize>(
    p: Participant<'_>,
    makers: [Participant<'_>; N],
    fills: &Fills<N>,
    market: u32,
) -> crate::Result<()> {
    let mut exposure = 0;
    let mut claim_delta = 0;
    let mut cash_delta = i128::from(fills.totals.fee_atoms);
    let mut account = |p: Participant<'_>, f: Fill| -> crate::Result<()> {
        let &(_, old, m) = p
            .legs
            .iter()
            .find(|r| r.0 == market)
            .ok_or(Error::IncompletePortfolio)?;
        exposure += f.position.q - old.q;
        claim_delta += net(f.position, m) - net(old, m);
        cash_delta += i128::from(f.cash) - i128::from(p.cash);
        Ok(())
    };
    account(p, fills.trader)?;
    for (p, fill) in makers.into_iter().zip(fills.makers) {
        if let Some(f) = fill {
            account(p, f)?
        }
    }
    if (exposure, claim_delta, cash_delta) != (0, 0, 0) {
        return Err(Error::Arithmetic);
    }
    Ok(())
}

fn snapshot() -> Snapshot {
    Snapshot {
        price: 100 * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
fn party<'a>(id: u8, rows: &'a [Row]) -> Participant<'a> {
    Participant {
        id: [id; 32],
        legs: rows,
        cash: 10000,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        base_limit: 100,
        restricted_markets: &[],
    }
}
fn order(buy: bool, q: u64) -> Limits<2> {
    Limits {
        candidates: [candidate(1), candidate(2)],
        buy,
        quantity: q,
        all_in: if buy { MAX_CASH as u64 } else { 0 },
        max_fee: MAX_CASH as u64,
        execution: Execution::Best,
    }
}
fn points(l: &Limits<2>, pairs: [(u64, u64); 2]) -> [Quote; 2] {
    core::array::from_fn(|i| Quote {
        candidate: l.candidates[i],
        live: true,
        lots: pairs[i].0,
        gross_atoms: pairs[i].1,
    })
}
fn compare(
    l: Limits<2>,
    q: [Quote; 2],
    p: Participant,
    makers: [Participant; 2],
    stress: u16,
) -> Result<(), Error> {
    let full = plan_route(0, stress, &l, q, p, makers);
    let mut fast = Evaluator::new(0, stress, l, p, makers);
    let expected = full.as_ref().map(|f| f.totals).map_err(|e| *e);
    assert_eq!(fast.check(q), expected);
    assert_eq!(fast.check(q), expected);
    let f = full?;
    let dir = if l.buy { 1 } else { -1 };
    let t = Portfolio::prepare(p, 0)?.plan(
        dir * i128::from(l.quantity),
        f.totals.gross_atoms,
        f.totals.fee_atoms,
        0,
    )?;
    assert_eq!(t, f.trader);
    for i in 0..2 {
        if let Some(fill) = f.makers[i] {
            assert_eq!(
                Portfolio::prepare(makers[i], 0)?.plan(
                    -dir * i128::from(q[i].lots),
                    q[i].gross_atoms,
                    0,
                    stress
                )?,
                fill
            );
            let old = makers[i].legs.iter().find(|r| r.0 == 0).unwrap().1;
            let d = hard_domain(
                old.q,
                makers[i].base_limit,
                l.buy,
                !makers[i].restricted_markets.is_empty(),
                l.quantity,
            );
            assert!(d.is_some_and(|(a, b)| (a..=b).contains(&q[i].lots)));
        }
    }
    let authoritative = fast.winner(q)?;
    assert_eq!(authoritative.trader, f.trader);
    assert_eq!(authoritative.makers, f.makers);
    conserve(p, makers, &authoritative, 0)
}

#[test]
fn varied_quotes_and_portfolios_match_authoritative_transitions() {
    let mut seed = 0x2026120623u64;
    let mut draw = |upper: u64| {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        seed % upper
    };
    let mut accepted = 0;
    for _ in 0..12000 {
        let (q0, q1, q2) = (
            draw(17) as i16 - 8,
            draw(17) as i16 - 8,
            draw(17) as i16 - 8,
        );
        let (cash, reserve, extra) = (draw(201) as u16, draw(25) as u8, draw(7) as u8);
        let (x, y, price1, price2) = (
            draw(9) as u8,
            draw(9) as u8,
            50 + draw(111) as u16,
            50 + draw(111) as u16,
        );
        let (cents, index, carry, bits) = (
            draw(100) as u8,
            draw(55) as i8 - 27,
            draw(101) as i8 - 50,
            draw(65536) as u16,
        );
        let count = [1, 4, 8, 16][usize::from(bits % 4)];
        let m = Snapshot {
            price: 100 * SCALE + i128::from(cents) * SCALE / 100,
            index: i128::from(index),
            ..snapshot()
        };
        let position = |q: i16, offset: i128| {
            let mut pos = Position::default();
            if q != 0 {
                pos = pos
                    .fill(i128::from(q), 99 * SCALE + PRICE_QUANTUM, 1)
                    .unwrap();
            }
            pos.trading = i128::from(carry) * SCALE / 3 + offset;
            pos.funding = -i128::from(index) * SCALE / 13;
            pos
        };
        let mut rows = vec![(0, position(q0, 0), m)];
        for id in 1..count {
            let mut pos = position(if id % 4 == 0 { 1 } else { 0 }, id as i128 * SCALE / 2);
            if id % 2 == 1 {
                pos.trading = pos.trading.abs();
            } else {
                pos.trading = -pos.trading.abs();
            }
            rows.push((
                id as u32,
                pos,
                Snapshot {
                    price: 47 * SCALE + PRICE_QUANTUM,
                    ..m
                },
            ));
        }
        let a = [(0, position(q1, 2), m)];
        let b = [(0, position(q2, -4), m)];
        let cash = u64::from(cash);
        let restrictions: &[u32] = match (bits >> 2) % 5 {
            0 => &[0],
            1 if count > 1 => &[1],
            2 if count > 1 => &[0, 1],
            _ => &[],
        };
        let p = Participant {
            cash: if bits & 32 != 0 { cash + 2000 } else { cash },
            reserved: u64::from(reserve),
            extra_risk_reservation: u64::from(extra),
            restricted_markets: restrictions,
            ..party(0, &rows)
        };
        let makers = [
            Participant {
                cash,
                funded_fraction: ((i128::from(cents) * SCALE) / 100) as u64,
                base_limit: u64::from((bits >> 8) % 14),
                reserved: u64::from(reserve),
                restricted_markets: if bits & 64 != 0 { &[0] } else { &[] },
                ..party(1, &a)
            },
            Participant {
                cash: cash + u64::from(extra),
                ..party(2, &b)
            },
        ];
        let (x, y) = (u64::from(x), u64::from(y));
        let buy = bits & 128 != 0;
        let mut l = order(buy, x + y);
        if bits & 16 != 0 {
            l.execution = Execution::Explicit([x, y])
        }
        if bits % 29 == 0 {
            l.max_fee = 0;
        }
        if bits % 31 == 0 {
            l.all_in = if buy { 1 } else { u64::MAX };
        }
        let q = points(&l, [(x, x * u64::from(price1)), (y, y * u64::from(price2))]);
        let result = compare(l, q, p, makers, (bits % 3001) as u16);
        accepted += usize::from(result.is_ok());
    }
    assert!(accepted > 100 && accepted < 11900);
}
#[test]
fn nonprefix_and_default_reductions() {
    let m = snapshot();
    let blank = [(0, Position::default(), m)];
    let carried = [(0, Position::default().fill(2, 100 * SCALE, 0).unwrap(), m)];
    let makers = [
        Participant {
            cash: 9,
            ..party(1, &carried)
        },
        party(2, &blank),
    ];
    for (z, g, ok) in [(1, 90, false), (2, 200, true), (3, 330, false)] {
        let l = order(true, z);
        assert_eq!(
            compare(
                l,
                points(&l, [(z, g), (0, 0)]),
                party(0, &blank),
                makers,
                200
            ),
            if ok { Ok(()) } else { Err(Error::Minimum) }
        );
    }
    for (cash, lots, entry, mark, price, ok) in [
        (100, 1, 100, 100, 94, true),
        (1, 2, 1, 10, 12, false),
        (1, 2, 1, 30, 30, true),
        (100, -1, 100, 100, 100, false),
    ] {
        let m = Snapshot {
            price: mark * SCALE,
            ..snapshot()
        };
        let rows = [(
            0,
            Position::default().fill(lots, entry * SCALE, 0).unwrap(),
            m,
        )];
        let flat = [(0, Position::default(), m)];
        let l = order(false, 1);
        let p = Participant {
            cash,
            restricted_markets: &[0],
            ..party(0, &rows)
        };
        assert_eq!(
            compare(
                l,
                points(&l, [(1, price), (0, 0)]),
                p,
                [party(1, &flat), party(2, &flat)],
                0
            )
            .is_ok(),
            ok
        );
    }
}
#[test]
fn identity_envelope_and_fault_precedence() {
    let m = snapshot();
    let blank = [(0, Position::default(), m)];
    let p = party(0, &blank);
    let l = order(true, 1);
    let q = points(&l, [(1, 100), (0, 0)]);
    let makers = [party(1, &blank), party(2, &blank)];
    let run = |p, mk, qs| compare(l, qs, p, mk, 0);
    assert_eq!(run(p, [makers[0], makers[0]], q), Err(Error::Restricted));
    let mut changed = q;
    changed[0].candidate.depth_epoch += 1;
    assert_eq!(run(p, makers, changed), Err(Error::Restricted));
    changed = q;
    changed[1].candidate.depth_epoch += 1;
    assert_eq!(run(p, makers, changed), Ok(()));
    let other = [(0, Position::default(), Snapshot { index: 2, ..m })];
    assert_eq!(
        run(
            p,
            [
                Participant {
                    reserved: 999999,
                    legs: &other,
                    ..makers[0]
                },
                makers[1]
            ],
            q
        ),
        Err(Error::IncompletePortfolio)
    );
    let unsorted = [blank[0], blank[0]];
    assert_eq!(
        run(
            Participant {
                legs: &unsorted,
                ..p
            },
            makers,
            q
        ),
        Err(Error::IncompletePortfolio)
    );
    let saturated = [(
        0,
        Position {
            q: 1,
            basis: 100 * SCALE,
            checkpoint: 1,
            funding: MAX_COEFFICIENT,
            ..Position::default()
        },
        m,
    )];
    assert_eq!(
        run(
            Participant {
                legs: &saturated,
                ..p
            },
            makers,
            q
        ),
        Err(Error::Bounds)
    );
    assert_eq!(
        run(
            Participant {
                cash: 1,
                reserved: 1,
                legs: &saturated,
                ..p
            },
            makers,
            q
        ),
        Err(Error::Debt)
    );
    let mut bad = q;
    bad[0].gross_atoms = MAX_CASH as u64 + 1;
    assert_eq!(run(p, makers, bad), Err(Error::Bounds));
    assert_eq!(
        run(
            Participant {
                funded_fraction: SCALE as u64,
                ..p
            },
            makers,
            q
        ),
        Err(Error::Bounds)
    );
    let fine = [(
        0,
        Position::default(),
        Snapshot {
            price: m.price + 1,
            ..m
        },
    )];
    assert_eq!(
        run(Participant { legs: &fine, ..p }, makers, q),
        Err(Error::Bounds)
    );
    assert_eq!(
        hard_domain(MAX_LOTS, MAX_LOTS as u64, true, false, 2 * MAX_LOTS as u64),
        Some((1, 2 * MAX_LOTS as u64))
    );

    // Exact 2e8-lot reversal at 1 atom/lot, and gross price rejection at the global envelope.
    let wide = Snapshot {
        price: SCALE,
        initial_bps: 0,
        maintenance_bps: 0,
        index: 0,
    };
    let long = [(
        0,
        Position::default().fill(MAX_LOTS, SCALE, 0).unwrap(),
        wide,
    )];
    let short = [(
        0,
        Position::default().fill(-MAX_LOTS, SCALE, 0).unwrap(),
        wide,
    )];
    let qmax = 2 * MAX_LOTS as u64;
    let l = order(true, qmax);
    let t = Participant {
        base_limit: MAX_LOTS as u64,
        cash: MAX_CASH as u64,
        ..party(0, &short)
    };
    let a = Participant {
        base_limit: MAX_LOTS as u64,
        ..party(1, &long)
    };
    assert_eq!(
        compare(
            l,
            points(&l, [(qmax, qmax), (0, 0)]),
            t,
            [a, party(2, &short)],
            0
        ),
        Ok(())
    );
    assert_eq!(
        Portfolio::prepare(p, 0)
            .unwrap()
            .plan(1, (MAX_PRICE / SCALE + 1) as u64, 0, 0),
        Err(Error::Bounds)
    );
}

#[test]
fn complete_flat_claims_and_malformed_witnesses_remain_visible() {
    let s = snapshot();
    let flat = Position::default();
    let claim = Position {
        trading: 6 * SCALE,
        ..flat
    };
    let debt = Position {
        funding: -5 * SCALE,
        ..flat
    };
    let rows = [(0, flat, s), (1, claim, s), (2, debt, s)];
    let lane = [(0, flat, s)];
    let p = Participant {
        cash: 15,
        restricted_markets: &[1],
        ..party(0, &rows)
    };
    let m = [party(1, &lane), party(2, &lane)];
    let l = order(true, 1);
    let q = points(&l, [(1, 100), (0, 0)]);
    let cache = Portfolio::prepare(p, 0).unwrap();
    assert_eq!(
        (cache.before.equity, cache.before.eligible),
        (16 * SCALE, 10 * SCALE)
    );
    assert_eq!(compare(l, q, p, m, 0), Err(Error::Minimum));
    let malformed = Evaluator::new(
        0,
        0,
        l,
        Participant {
            restricted_markets: &[99],
            ..p
        },
        m,
    );
    assert_eq!(malformed.verified_domains(), None);
    let stale = [(0, flat, Snapshot { index: 1, ..s })];
    let mut e = Evaluator::new(
        0,
        0,
        l,
        p,
        [
            Participant {
                legs: &stale,
                ..m[0]
            },
            m[1],
        ],
    );
    assert!(e.verified_domains().is_none());
    assert_eq!(
        e.check(q),
        plan_route(
            0,
            0,
            &l,
            q,
            p,
            [
                Participant {
                    legs: &stale,
                    ..m[0]
                },
                m[1]
            ]
        )
        .map(|f| f.totals)
    );
}
#[test]
fn funded_fractions_rounding_and_exact_fee_boundaries() {
    let pos = Position {
        funding: -4 * SCALE / 10,
        ..Position::default()
    };
    let p = [(0, pos, snapshot())];
    let lane = Participant {
        cash: 10,
        funded_fraction: (6 * SCALE / 10) as u64,
        ..party(1, &p)
    };
    let h = Portfolio::prepare(lane, 0)
        .unwrap()
        .plan(1, 100, 0, 0)
        .unwrap()
        .after;
    assert_eq!((h.eligible, h.initial_atoms), (102 * SCALE / 10, 10));
    let raised = [(
        0,
        pos,
        Snapshot {
            price: 100 * SCALE + PRICE_QUANTUM,
            ..snapshot()
        },
    )];
    assert_eq!(
        Portfolio::prepare(
            Participant {
                legs: &raised,
                ..lane
            },
            0
        )
        .unwrap()
        .plan(1, 100, 0, 0),
        Err(Error::Minimum)
    );
    let blank = [(0, Position::default(), snapshot())];
    let trader = party(0, &blank);
    let makers = [party(1, &blank), party(2, &blank)];
    let l = order(false, 2);
    for (g, fee) in [(5000, 1), (5001, 2)] {
        let qs = points(&l, [(1, 2500), (1, g - 2500)]);
        let exact = Limits {
            all_in: 4999,
            max_fee: fee,
            ..l
        };
        assert!(compare(exact, qs, trader, makers, 200).is_ok());
        assert_eq!(
            compare(
                Limits {
                    all_in: 5000,
                    ..exact
                },
                qs,
                trader,
                makers,
                200
            ),
            Err(Error::Minimum)
        );
        assert_eq!(
            compare(
                Limits {
                    max_fee: fee - 1,
                    ..exact
                },
                qs,
                trader,
                makers,
                200
            ),
            Err(Error::Minimum)
        );
    }
}
