//! Local GPR17 comparison journal for two finite books.
//! Signed synthetic inputs. No tokens, price authentication or release entrypoints.
use pinocchio::{error::ProgramError, AccountView, Address, ProgramResult};
#[path = "../../engine.rs"]
#[allow(dead_code)]
mod engine;
#[path = "../../rules.rs"]
#[allow(dead_code)]
mod rules;
use engine::{mark, Cut, Source};
use rivalt_v03_core::{
    cross_liquidation::take,
    default::{MarketPolicy, SettlementStatus},
    risk::Snapshot,
    takeover::Receiver,
    Position, BPS, SCALE as U,
};
pinocchio::entrypoint!(process);
const SIZE: usize = 4096;
const ROW: usize = 128;
const HEADER: usize = 256;
const BOOK: usize = ROW * 8;
fn check(b: bool, n: u32) -> ProgramResult {
    if b {
        Ok(())
    } else {
        Err(ProgramError::Custom(17000 + n))
    }
}
fn get(d: &[u8], i: usize) -> i128 {
    i128::from_le_bytes(d[i..i + 16].try_into().unwrap())
}
fn set(d: &mut [u8], i: usize, v: i128) {
    d[i..i + 16].copy_from_slice(&v.to_le_bytes())
}
fn base(g: u8, i: usize) -> usize {
    HEADER + g as usize * BOOK + i * ROW
}
fn save(d: &mut [u8], g: u8, i: usize, r: &Source) {
    let p = r.position;
    for (j, v) in [
        p.q,
        p.basis,
        p.checkpoint,
        r.free,
        r.locked,
        r.payable,
        p.trading,
        p.funding,
    ]
    .into_iter()
    .enumerate()
    {
        set(d, base(g, i) + 16 * j, v);
    }
}
#[inline(never)]
fn load(d: &[u8], i: usize) -> Source {
    let b = base(d[2], i);
    Source {
        position: Position {
            q: get(d, b),
            basis: get(d, b + 16),
            checkpoint: get(d, b + 32),
            trading: get(d, b + 96),
            funding: get(d, b + 112),
        },
        free: get(d, b + 48),
        locked: get(d, b + 64),
        payable: get(d, b + 80),
        peer: None,
    }
}
#[inline(never)]
fn post(d: &mut [u8], c: &Cut) -> ProgramResult {
    let after = c.post();
    check(c.disabled(&after).is_empty(), 3)?;
    d[1] += 1;
    d[2] = if d[0] == 1 { 0 } else { d[1] };
    for (i, r) in after.iter().enumerate() {
        save(d, d[2], i, r);
    }
    set(d, 16, c.gross);
    set(d, 32, c.budget);
    set(d, 48, get(d, 48) + c.dust);
    Ok(())
}
#[inline(never)]
fn cross(d: &mut [u8], args: &[u8]) -> ProgramResult {
    let cash = args[2] as i128;
    let price = args[3] as i128;
    let loss = args[4] as i128;
    let capacity = args[5] as i128;
    check(
        (20..=40).contains(&cash)
            && (70..=100).contains(&price)
            && (1..=10).contains(&loss)
            && capacity <= 1,
        2,
    )?;
    let eth = mark(80);
    let btc = mark(price);
    let mut rows = vec![
        Source::open(1, 100, 20 - loss),
        Source::open(-1, 100, 30),
        Source::open(1, 60, cash),
        Source::open(-1, 60, 60),
    ];
    let peer = Source::open(1, 100, 0).position;
    rows[2].peer = Some((10, peer, btc));
    for (i, r) in rows.iter().enumerate() {
        save(d, 0, i, r);
    }
    let original = rows[2].health(eth, false);
    let first = Cut::plan(&rows, eth, 0, (0, 1), false);
    let x = first.effect(2);
    let measured = x.health(eth, false);
    set(d, 64, original / BPS);
    set(d, 80, measured / BPS);
    set(d, 96, U);
    set(d, 112, 0);
    set(d, 128, 0);
    if measured > 0 {
        set(d, 144, measured / BPS);
        return post(d, &first);
    }
    check(capacity == 1, 3)?;
    let after = move_btc(cash, eth, btc, peer, &x, measured)?;
    set(d, 96, after.q * U);
    set(d, 112, after.trading);
    set(d, 128, U);
    rows[2].peer = Some((10, after, btc));
    let joint = Cut::plan(&rows, eth, 0, (0, 1), false);
    set(d, 144, joint.effect(2).health(eth, false) / BPS);
    post(d, &joint)
}
#[inline(never)]
fn move_btc(
    cash: i128,
    eth: Snapshot,
    btc: Snapshot,
    peer: Position,
    x: &Source,
    measured: i128,
) -> Result<Position, ProgramError> {
    let ok = |market| MarketPolicy {
        market,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let receiver = Receiver {
        position: Position::default(),
        committed_cash: 30,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 1,
    };
    // Equivalent score only. The temporary credit is never posted as trading income.
    let view = Position {
        trading: rules::credit(x.locked, eth.price / 20, 0),
        ..x.position
    };
    let step = take(
        cash,
        0,
        &[(10, peer, btc), (11, view, eth)],
        &[ok(10), ok(11)],
        10,
        1,
        receiver,
        0,
    )
    .map_err(|_| ProgramError::Custom(17003))?;
    check(
        step.previous.normal.surplus_bps == measured
            && step.receiver_after.q == 1
            && step.receiver_after.basis == btc.price
            && step.source_after.trading == btc.price - 100 * U,
        4,
    )?;
    Ok(step.source_after)
}
#[inline(never)]
fn start(d: &mut [u8]) -> ProgramResult {
    let mut rows = vec![];
    for (i, (q, p, c)) in [
        (1, 89, 12),
        (-1, 100, 16),
        (-1, 89, 10),
        (1, 89, 30),
        (0, 0, 0),
        (0, 0, 0),
        (0, 0, 0),
    ]
    .into_iter()
    .enumerate()
    {
        let s = Source::open(q, p, c);
        save(d, 0, i, &s);
        rows.push(s);
    }
    post(d, &Cut::plan(&rows, mark(67), 11 * U, (0, 1), false))
}
#[inline(never)]
fn second(d: &mut [u8]) -> ProgramResult {
    let mut rows: Vec<_> = (0..7).map(|i| load(d, i)).collect();
    for (i, q, c) in [(0, -1, 18), (4, 1, 20), (5, -1, 10), (6, 1, 20)] {
        check(
            rows[i].position.q == 0
                && rows[i].free == 0
                && rows[i].payable == 0
                && rows[i].locked == 0,
            5,
        )?;
        rows[i] = Source::open(q, 67, c);
    }
    let mut s = mark(79);
    s.index = 115 * U / 10000;
    s.price += s.index;
    check(rows[2].health(s, false) > 0, 6)?;
    post(d, &Cut::plan(&rows, s, 0, (5, 3), false))
}
fn process(id: &Address, accounts: &mut [AccountView], args: &[u8]) -> ProgramResult {
    check(accounts.len() == 1 && args.len() == 6, 1)?;
    let a = &mut accounts[0];
    check(
        a.owned_by(id) && a.is_writable() && a.is_signer() && a.data_len() == SIZE,
        1,
    )?;
    let mut d = a.try_borrow_mut()?;
    check(matches!(args[1], 1 | 2), 2)?;
    match args[0] {
        1 | 2 => {
            check(d[0] == 0, 2)?;
            d[0] = args[1];
            d[3] = args[0];
            if args[0] == 1 {
                cross(&mut d, args)
            } else {
                start(&mut d)
            }
        }
        3 => {
            check(d[0] == args[1] && d[3] == 2 && d[1] == 1, 2)?;
            second(&mut d)
        }
        4 => {
            check(d[0] == 2 && args[1] == 2 && d[2] > 0, 2)?;
            let p = base(d[2], 0);
            d.copy_within(p..p + BOOK, HEADER);
            d[HEADER + BOOK..HEADER + 3 * BOOK].fill(0);
            d[2] = 0;
            Ok(())
        }
        _ => Err(ProgramError::InvalidInstructionData),
    }
}
