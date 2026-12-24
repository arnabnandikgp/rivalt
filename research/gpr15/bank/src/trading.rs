use super::*;
// Disposable wrapper around the actual unified core plan_route. The fixture
// designates row 32 as a trader and 33 as its willing counterparty for the route sequence.
use rivalt_v03_core::{
    risk::{FundedContribution, Snapshot},
    routing::{plan_route, Candidate, Execution, Limits, Participant, Quote},
    Position as CorePosition, SCALE,
};

fn party<'a>(id: u8, c: i128, rows: &'a [(u32, CorePosition, Snapshot)]) -> Participant<'a> {
    Participant {
        id: [id; 32],
        cash: (c / SCALE) as u64,
        funded_fraction: (c % SCALE) as u64,
        reserved: 0,
        extra_risk_reservation: 0,
        base_limit: 4,
        restricted_markets: &[],
        legs: rows,
    }
}
fn leg(p: &[u8], at: usize) -> CorePosition {
    CorePosition {
        q: num(p, at),
        basis: num(p, at + 16),
        trading: num(p, at + 32),
        funding: num(p, at + 48),
        checkpoint: num(p, at + 64),
    }
}

#[inline(never)]
pub fn route(r: &mut [u8], p: &mut [u8], i: usize, d: &[u8]) -> ProgramResult {
    check!(
        i == 0
            && d.len() == 9
            && get(r, 64) == 2
            && get(r, 608) == 1
            && get(r, 96) as i128 == 70 * SCALE,
        19
    );
    check!(slices::current(r, p, 32), 16);
    check!(get(p, 56) == get(d, 1) && d[0] < 4, 7);
    let buy = d[0] % 2 == 1;
    let qty = 1 + (d[0] / 2) as u64;
    let trader = row(32);
    let maker = row(33);
    check!(
        nrows(p) > 33 && SCALE == U && get(p, trader + 120) == 0 && get(p, maker + 120) == 0,
        9
    );
    let market = Snapshot {
        price: num(r, 96),
        index: num(r, 112),
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let tl = [(0, leg(p, trader), market)];
    let ml = [(0, leg(p, maker), market)];
    check!(tl[0].1.q.abs() <= 2 && ml[0].1.q == -tl[0].1.q, 19);
    let candidate = Candidate {
        id: 4,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    };
    let limit = Limits {
        candidates: [candidate],
        buy,
        quantity: qty,
        all_in: if buy { 70 * qty + 1 } else { 70 * qty - 1 },
        max_fee: 1,
        execution: Execution::Explicit([qty]),
    };
    let quote = Quote {
        candidate,
        live: true,
        lots: qty,
        gross_atoms: 70 * qty,
    };
    let plan = plan_route(
        0,
        200,
        &limit,
        [quote],
        party(1, num(p, trader + 80), &tl),
        [party(2, num(p, maker + 80), &ml)],
    )
    .map_err(|_| err(20))?;
    let second = plan.makers[0].ok_or(err(20))?;
    check!(
        plan.trader.position.q + second.position.q == 0 && plan.totals.fee_atoms == 1,
        20
    );
    // The two local tick records live in unused header bytes. This measures the
    // pure risk contribution, without modifying release directory accounts.
    for (at, tick_at, fill) in [(trader, 240, plan.trader), (maker, 248, second)] {
        let cash = fill.cash as i128 * SCALE + num(p, at + 80) % SCALE;
        let pos = fill.position;
        let tick = if pos.q == 0 {
            i64::MIN
        } else {
            FundedContribution::from_funded(pos, cash)
                .and_then(|c| c.tick(SCALE))
                .map_err(|_| err(20))?
                .0 as i64
        };
        put(p, tick_at, tick as u64);
        for (j, x) in [
            pos.q,
            pos.basis,
            pos.trading,
            pos.funding,
            pos.checkpoint,
            cash,
        ]
        .iter()
        .enumerate()
        {
            set(p, at + 16 * j, *x);
        }
    }
    add(r, 192, -SCALE);
    add(r, 256, SCALE);
    bump(p, 56);
    Ok(())
}
