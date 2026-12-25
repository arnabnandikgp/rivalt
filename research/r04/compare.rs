//! Differential adapter for the actual pure route planner and receiver acceptance.
use rivalt_v03_core::{
    risk::{portfolio_funded, Snapshot},
    routing::{plan_route, Candidate, Execution, Limits, Participant, Quote},
    takeover::Receiver,
    Position, SCALE,
};
use std::io::{self, BufRead, Write};

fn row(values: &[i128]) -> Option<[i128; 8]> {
    let [s, q, entry, funding, cash, half, lots, px, other, next]: [i128; 10] =
        values.try_into().unwrap();
    let snap = Snapshot {
        price: 100 * SCALE,
        index: funding * SCALE,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let old = Position::default().fill(s * q, entry * SCALE, 0).unwrap();
    let frac = half * SCALE / 2;
    let a = [(1, old, snap)];
    let b = [(1, Position::default(), snap)];
    let before = portfolio_funded(cash * SCALE + frac, 0, &a).unwrap();
    if before.surplus_bps <= 0 || lots == 0 || lots > q {
        return None;
    }
    let candidate = Candidate {
        id: 7,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    };
    let gross = (px * lots) as u64;
    let quote = Quote {
        candidate,
        live: true,
        lots: lots as u64,
        gross_atoms: gross,
    };
    let limits = Limits {
        candidates: [candidate],
        buy: s < 0,
        quantity: lots as u64,
        all_in: if s < 0 { gross + 1 } else { gross - 1 },
        max_fee: 1,
        execution: Execution::Explicit([lots as u64]),
    };
    let owner = Participant {
        id: [1; 32],
        cash: cash as u64,
        funded_fraction: frac as u64,
        reserved: 0,
        extra_risk_reservation: 0,
        base_limit: 10,
        restricted_markets: &[],
        legs: &a,
    };
    let maker = Participant {
        id: [2; 32],
        cash: other as u64,
        funded_fraction: 0,
        legs: &b,
        ..owner
    };
    let trade = plan_route(1, 200, &limits, [quote], owner, [maker]).ok()?;
    let r = trade.trader;
    let m = trade.makers[0].unwrap();
    if r.after.surplus_bps <= 0 || !r.after.admits(2).unwrap() {
        return None;
    }
    let receiver = Receiver {
        position: r.position,
        committed_cash: r.cash.into(),
        reserved_cash: 0,
        max_base: 10,
        reserved_base: 0,
        stress_atoms: 2,
    };
    let succeeds = receiver.accept(1, snap, s * next, frac).is_ok();
    Some([
        r.position.q,
        r.position.basis / SCALE,
        r.position.trading / SCALE,
        r.position.funding / SCALE,
        r.position.checkpoint / SCALE,
        r.cash.into(),
        m.position.q,
        i128::from(succeeds),
    ])
}

fn main() {
    let mut out = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let v: Vec<_> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        match row(&v) {
            None => writeln!(out, "-").unwrap(),
            Some(xs) => writeln!(
                out,
                "{} {} {} {} {} {} {} {}",
                xs[0], xs[1], xs[2], xs[3], xs[4], xs[5], xs[6], xs[7]
            )
            .unwrap(),
        }
    }
}
