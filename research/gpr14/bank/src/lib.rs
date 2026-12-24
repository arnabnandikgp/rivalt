//! Disposable local journal. No token, CPI, wallet withdrawal or release instruction.
use pinocchio::{
    error::ProgramError,
    sysvars::{clock::Clock, Sysvar},
    AccountView, Address, ProgramResult,
};
mod math;
use math::*;
pinocchio::entrypoint!(process);
const SPACE: usize = 9600;
const HEAD: usize = 256;
const STEP: usize = 224;
const ROOT: usize = 32768;
const DIR: usize = 1920;
const WIDTH: usize = 48;
const SUM: usize = 288;

const MAGIC: u64 = 140013;
const PAGE: u64 = 140014;
type Res<T> = Result<T, ProgramError>;
fn err(n: u32) -> ProgramError {
    ProgramError::Custom(14000 + n)
}
macro_rules! check {
    ($ok:expr,$n:expr) => {
        if !($ok) {
            return Err(err($n));
        }
    };
}
fn get(b: &[u8], j: usize) -> u64 {
    u64::from_le_bytes(b[j..j + 8].try_into().unwrap())
}
fn put(b: &mut [u8], j: usize, x: u64) {
    b[j..j + 8].copy_from_slice(&x.to_le_bytes())
}
fn num(b: &[u8], j: usize) -> i128 {
    i128::from_le_bytes(b[j..j + 16].try_into().unwrap())
}
fn set(b: &mut [u8], j: usize, x: i128) {
    b[j..j + 16].copy_from_slice(&x.to_le_bytes())
}
fn add(b: &mut [u8], j: usize, x: i128) {
    set(b, j, num(b, j) + x)
}
fn small(b: &[u8], j: usize) -> i128 {
    u16::from_le_bytes([b[j], b[j + 1]]) as i128
}
fn signed(b: &[u8], j: usize) -> i128 {
    small(b, j) as i16 as i128
}
fn pages(r: &[u8]) -> usize {
    get(r, 56) as usize
}
fn base(i: usize) -> usize {
    DIR + i * WIDTH
}
fn nrows(p: &[u8]) -> usize {
    get(p, 48) as usize
}
fn row(i: usize) -> usize {
    HEAD + STEP * i
}
fn bump(b: &mut [u8], j: usize) {
    put(b, j, get(b, j) + 1)
}
fn check_vault(r: &[u8]) -> ProgramResult {
    check!(
        num(r, 176)
            == num(r, 192) + num(r, 208) + num(r, 224) + num(r, 256) + num(r, 272) + num(r, 576),
        3
    );
    Ok(())
}

#[inline(never)]
fn register(r: &mut [u8], p: &mut [u8], i: usize, d: &[u8]) -> ProgramResult {
    check!(
        get(r, 64) == 0 && i < pages(r) && get(p, 0) == 0 && r[base(i) + 32] == 0,
        4
    );
    let count = (get(r, 600) as usize - 40 * i).min(40);
    check!(d.len() == count / 2 * 24, 1);
    put(p, 0, PAGE);
    put(p, 40, i as u64);
    put(p, 48, count as u64);
    let mut cash = 0;
    let mut old = 0;
    for (k, a) in d.chunks_exact(24).enumerate() {
        let q = a[0] as i128;
        let kind = a[1] as u64;
        let shared = a[2] as u64;
        let price = u32::from_le_bytes(a[4..8].try_into().unwrap()) as i128;
        let cp = signed(a, 8);
        let t = signed(a, 10);
        let f = signed(a, 12);
        let prior = small(a, 22) * M;
        check!(
            q <= 4 && kind <= 2 && shared <= 1 && (shared == 0 || k % 2 == 0) && a[3] == 0,
            5
        );
        check!(
            (1..=200000).contains(&price) && cp.abs() <= 5000 && t.abs() <= 9000 && f.abs() <= 4000,
            5
        );
        check!(small(a, 18) < 1000 && small(a, 20) < 1000, 5);
        for s in 0..2 {
            let at = row(2 * k + s);
            let sign = 1 - 2 * s as i128;
            let c = small(a, 14 + 2 * s) * U + small(a, 18 + 2 * s) * M;
            set(p, at, q * sign);
            set(p, at + 16, q * sign * price * M);
            set(p, at + 32, sign * t * M);
            set(p, at + 48, sign * f * M);
            set(p, at + 64, q * sign * cp * M);
            set(p, at + 80, c);
            set(p, at + 96, if s == 1 { prior } else { 0 });
            put(p, at + 112, if s == 0 { kind } else { shared * 4 });
            cash += c;
        }
        old += prior;
    }
    add(r, 176, cash + old);
    add(r, 192, cash);
    add(r, 208, old);
    r[base(i) + 32] = 1;
    bump(r, 48);
    Ok(())
}

#[inline(never)]
fn quote(r: &mut [u8], d: &[u8], slot: u64) -> ProgramResult {
    check!(d.len() == 32 && get(r, 48) == get(r, 56), 6);
    let px = get(d, 0) as i128;
    let funding = get(d, 8) as i64 as i128;
    let peer = get(d, 16) as i64 as i128;
    check!(
        (1000..=200000).contains(&px) && funding.abs() <= 10000 && peer.abs() <= 50000,
        5
    );
    check!(get(d, 24) == get(r, 80), 7);
    put(r, 72, get(r, 608) + 1);
    bump(r, 80);
    put(r, 64, 1);
    put(r, 88, slot + 1200);
    set(r, 96, px * M);
    set(r, 112, funding * M);
    set(r, 128, peer * M);
    put(r, 144, get(r, 56));
    put(r, 152, 0);
    put(r, 160, 0);
    r[SUM..576].fill(0);
    for j in 0..pages(r) {
        r[base(j) + 32] = 1;
    }
    Ok(())
}

const WINDOW: usize = 4;
fn hist(e: u64) -> usize {
    640 + 320 * ((e - 1) % 4) as usize
}
fn quota(i: usize, e: u64) -> usize {
    base(i) + 40 + 2 * ((e - 1) % 4) as usize
}

#[derive(Clone, Copy)]
struct Position {
    q: i128,
    basis: i128,
    credit: i128,
    checkpoint: i128,
    c: i128,
    kind: u64,
}
impl Position {
    fn read(p: &[u8], at: usize) -> Self {
        Self {
            q: num(p, at),
            basis: num(p, at + 16),
            credit: num(p, at + 32),
            checkpoint: num(p, at + 64) + num(p, at + 48),
            c: num(p, at + 80),
            kind: get(p, at + 112),
        }
    }
    fn restart(&mut self, q: i128, c: i128, r: &[u8], m: usize) {
        self.q = q;
        self.c = c;
        self.basis = q * num(r, m);
        self.credit = 0;
        self.checkpoint = q * num(r, m + 16);
    }
}

#[derive(Clone, Copy)]
struct Term {
    flow: Flow,
    ready: bool,
}

#[inline(never)]
fn term(r: &[u8], m: usize, x: &Position) -> Res<Term> {
    let price = num(r, m);
    let peer = num(r, m + 32);
    let open = x.q * price - x.basis;
    let t = open + x.credit;
    let d = x.q * num(r, m + 16) - x.checkpoint;
    let flow = value(t, d, x.c);
    let health = x.c + t - d;
    if x.kind == 2 {
        check!(
            peer >= 0 && flow.gap == 0 && 20 * (health + peer) > x.q.abs() * price + 100 * U + peer,
            14
        );
    }
    if x.kind == 1 {
        check!(flow.gap == 0, 14)
    }
    Ok(Term {
        flow,
        ready: x.kind & 3 == 0 && open >= 0 && 20 * health > x.q.abs() * price,
    })
}

// Consume only an age-ordered prefix of healthy opposite inventory.
// The same transition drives virtual reads and physical normalization.
#[inline(never)]
fn advance(r: &[u8], m: usize, x: &mut Position, left: &mut [u8; 2]) -> Res<(i128, i128)> {
    let t = term(r, m, x)?;
    let side = usize::from(x.q < 0);
    let size = x.q.abs();
    let closed = if t.flow.gap > 0 {
        size
    } else if t.ready {
        let take = reduce(left[side] as i128, 0, size);
        left[side] -= take as u8;
        take
    } else {
        0
    };
    let q = x.q - x.q.signum() * closed;
    let c = x.c - t.flow.take;
    let peer = if x.kind == 2 {
        100 * U + num(r, m + 32)
    } else {
        0
    };
    check!(
        (q == 0 && peer == 0) || 20 * c > q.abs() * num(r, m) + peer,
        12
    );
    x.restart(q, c, r, m);
    Ok((t.flow.gain, cleared(t.flow.gain, size, q.abs())))
}

#[inline(never)]
fn scan(r: &mut [u8], p: &mut [u8], i: usize) -> ProgramResult {
    let h = base(i) + 32;
    check!(r[h] == 1, 8);
    let end = get(r, 608);
    let start = get(p, 64);
    check!(start <= end && end - start <= WINDOW as u64, 16);
    let mut left = [[0u8; 2]; WINDOW];
    for e in start + 1..=end {
        let a = quota(i, e);
        left[(e - start - 1) as usize] = [r[a], r[a + 1]];
    }
    let mut sum = [0i128; 8];
    let mut floor = [0u8; 2];
    let mut weak = false;
    let mut net = 0i128;
    let mut cash = 0i128;
    for j in 0..nrows(p) {
        let at = row(j);
        let mut x = Position::read(p, at);
        for e in start + 1..=end {
            advance(r, hist(e), &mut x, &mut left[(e - start - 1) as usize])?;
        }
        net += x.q;
        cash += x.c;
        let t = term(r, 96, &x)?;
        sum[0] += t.flow.gain;
        sum[1] += t.flow.gap;
        sum[2] += t.flow.take;
        let side = usize::from(x.q < 0);
        if t.flow.gap > 0 {
            sum[3 + side] += x.q.abs();
        } else {
            let peer = if x.kind == 2 {
                100 * U + num(r, 128)
            } else {
                0
            };
            // Each weak eligible row imposes a minimum cumulative reduction on this page.
            let min = minimum(x.q.abs(), x.c - t.flow.take, num(r, 96), peer);
            match min {
                Some(0) => {}
                Some(k) if t.ready => floor[side] = (sum[5 + side] + k) as u8,
                _ => weak = true,
            }
            if t.ready {
                sum[5 + side] += x.q.abs();
            }
        }
        sum[7] += i128::from(get(p, at + 120) != 0);
    }
    check!(left == [[0; 2]; WINDOW], 15);
    for (j, v) in sum.iter().enumerate() {
        set(p, 80 + 16 * j, *v);
        add(r, SUM + 16 * j, *v);
    }
    set(p, 208, net);
    set(p, 224, cash);
    add(r, 416, net);
    add(r, 432, cash);
    r[h] = 2;
    r[h + 1] = sum[5] as u8;
    r[h + 2] = sum[6] as u8;
    r[h + 3] = floor[0];
    r[h + 4] = floor[1];
    r[h + 5] = u8::from(weak);
    put(r, 144, get(r, 144) - 1);
    Ok(())
}

// The seal touches only the root and traverses page summaries. No award is computed here.
#[inline(never)]
fn seal(r: &mut [u8]) -> ProgramResult {
    check!(get(r, 144) == 0, 8);
    check!(num(r, SUM + 112) == 0, 9);
    let g = num(r, SUM);
    let d = num(r, SUM + 16);
    let c = num(r, SUM + 32);
    check!(d > 0 && g == d + c, 10);
    let draw = d.min(num(r, 224)).min(num(r, 240));
    let budget = c + draw;
    check!(budget < g, 10);
    check!(num(r, 416) == 0 && num(r, 432) == num(r, 192), 15);
    let mut need = [num(r, SUM + 64), num(r, SUM + 48)];
    check!(
        need[0] <= num(r, SUM + 80) && need[1] <= num(r, SUM + 96),
        11
    );
    let e = get(r, 608) + 1;
    let m = hist(e);
    check!(e <= WINDOW as u64 || get(r, m + 288) == get(r, 56), 16);
    for i in 0..pages(r) {
        let h = base(i) + 32;
        check!(r[h] == 2 && r[h + 5] == 0, 12);
        for side in 0..2 {
            let used = need[side].min(r[h + 1 + side] as i128);
            check!(used >= r[h + 3 + side] as i128, 12);
            r[quota(i, e) + side] = used as u8;
            need[side] -= used;
        }
    }
    check!(need == [0, 0], 15);
    r[m..m + 320].fill(0);
    r.copy_within(96..144, m);
    r.copy_within(SUM..SUM + 112, m + 48);
    set(r, m + 160, budget);
    set(r, m + 176, draw);
    put(r, m + 296, e);
    add(r, 192, -c);
    add(r, 208, budget);
    add(r, 224, -draw);
    add(r, 240, -draw);
    put(r, 608, e);
    put(r, 64, 2);
    Ok(())
}
#[inline(never)]
fn change(r: &mut [u8], p: &mut [u8], i: usize, d: &[u8]) -> ProgramResult {
    check!(
        d.len() == 11 && (d[0] as usize) < nrows(p) && get(d, 3) == get(p, 56),
        7
    );
    check!(get(p, 64) == get(r, 608), 16);
    let k = d[0] as usize;
    let at = row(k);
    let q = num(p, at);
    let held = get(p, at + 120);
    let amount = d[2] as i128 * U;
    match d[1] {
        0 => {
            check!(
                held == 0 && q != 0 && amount > 0 && amount <= num(p, at + 80),
                9
            );
            put(p, at + 120, d[2] as u64);
            put(p, at + 128, Clock::get()?.slot + 1);
        }
        1 | 2 => {
            check!(held != 0, 9);
            if d[1] == 2 {
                check!(Clock::get()?.slot >= get(p, at + 128), 9);
            }
            put(p, at + 128, 0);
            put(p, at + 120, 0);
        }
        3 => {
            check!(
                held == 0
                    && num(p, at + 80) > amount
                    && 20 * (num(p, at + 80) - amount) > num(r, 96) * q.abs(),
                9
            );
            add(p, at + 80, -amount);
            add(r, 192, -amount);
            add(r, 576, amount);
        }
        4 => {
            check!(amount > 0, 9);
            add(p, at + 80, amount);
            add(r, 192, amount);
            add(r, 176, amount);
        }
        5 => {
            check!(held > 0 && amount > 0 && amount <= num(p, at + 80), 9);
            put(p, at + 120, d[2] as u64);
            put(p, at + 128, Clock::get()?.slot + 1);
        }
        6 => {
            // Matched one-lot reduction at the live mark. Never changes net face.
            check!(
                k % 2 == 0
                    && q > 0
                    && num(p, at + STEP) < 0
                    && held == 0
                    && get(p, at + STEP + 120) == 0,
                9
            );
            for (pos, delta) in [(at, -1i128), (at + STEP, 1)] {
                let old = num(p, pos);
                let open = old * num(r, 96) - num(p, pos + 16);
                let funding = num(p, pos + 64) - old * num(r, 112);
                add(p, pos + 32, open);
                add(p, pos + 48, funding);
                set(p, pos, old + delta);
                set(p, pos + 16, (old + delta) * num(r, 96));
                set(p, pos + 64, (old + delta) * num(r, 112));
            }
        }
        7 => {
            // Test-only voluntary takeover of one distressed long by an already funded flat.
            let to = d[2] as usize;
            check!(
                to < nrows(p) && k != to && q == 1 && held == 0 && get(p, at + 112) == 0,
                17
            );
            let buyer = row(to);
            let other = Position::read(p, buyer);
            let x = Position::read(p, at);
            check!(
                term(r, 96, &x)?.flow.gap > 0
                    && other.q == 0
                    && other.kind == 0
                    && other.credit == 0
                    && other.checkpoint == 0
                    && get(p, buyer + 120) == 0
                    && num(p, buyer + 96) == 0
                    && other.c * 10 >= num(r, 96),
                17
            );
            set(p, at + 32, x.credit + num(r, 96) - x.basis);
            set(p, at + 48, x.checkpoint - num(r, 112));
            for off in [0, 16, 64] {
                set(p, at + off, 0);
            }
            set(p, buyer, 1);
            set(p, buyer + 16, num(r, 96));
            set(p, buyer + 64, num(r, 112));
        }
        8 => {
            // Additional test insurance with matching draw allowance.
            check!(amount > 0, 9);
            for off in [176, 224, 240] {
                add(r, off, amount);
            }
        }
        9 => {
            // Consume a whole funded credit of a flat single-source owner inside this ledger.
            check!(
                get(p, 64) > 0
                    && q == 0
                    && held == 0
                    && amount > 0
                    && get(p, at + 112) == 0
                    && !(k % 4 == 3 && get(p, at - 2 * STEP + 112) == 4)
                    && num(p, at + 32) == 0
                    && num(p, at + 48) == 0
                    && num(p, at + 208) == 0
                    && num(p, at + 96) >= amount,
                18
            );
            add(p, at + 96, -amount);
            add(p, at + 80, amount);
            add(r, 208, -amount);
            add(r, 192, amount);
        }
        _ => return Err(err(1)),
    }
    bump(p, 56);
    bump(r, 168);
    let h = base(i) + 32;
    if get(r, 64) == 1 && r[h] == 2 {
        add(r, 416, -num(p, 208));
        add(r, 432, -num(p, 224));
        for j in 0..8 {
            add(r, SUM + 16 * j, -num(p, 80 + 16 * j));
        }
        r[h] = 1;
        bump(r, 144);
    }
    Ok(())
}
#[inline(never)]
fn normalize(r: &mut [u8], p: &mut [u8], i: usize, e: u64) -> ProgramResult {
    check!(e == get(p, 64) + 1 && e <= get(r, 608), 16);
    let m = hist(e);
    check!(get(r, m + 296) == e, 16);
    let gross = num(r, m + 48);
    let budget = num(r, m + 160);
    let a = quota(i, e);
    let mut left = [r[a], r[a + 1]];
    let mut gains = [0i128; 4];
    let mut clear = [0i128; 4];
    let mut totals = [0i128; 2];
    let mut carries = 0;
    let mut collected = 0;
    for j in 0..nrows(p) {
        let at = row(j);
        let mut x = Position::read(p, at);
        let before = x.c;
        let (gain, available) = advance(r, m, &mut x, &mut left)?;
        collected += before - x.c;
        set(p, at + 144, x.q);
        set(p, at + 160, x.c);
        set(p, at + 176, num(p, at + 96));
        set(p, at + 192, num(p, at + 208));
        let m = j % 4;
        gains[m] = gain;
        clear[m] = available;
        if m == 3 {
            let group = at - 3 * STEP;
            let shared = get(p, group + STEP + 112) == 4;
            for pos in 0..4 {
                if shared && pos == 3 {
                    continue;
                }
                let mut g = gains[pos];
                let mut available = clear[pos];
                if shared && pos == 1 {
                    g += gains[3];
                    available += clear[3];
                }
                let award = share(g, budget, gross).ok_or(err(13))?;
                let unlocked = share(available, budget, gross).ok_or(err(13))?;
                if shared && pos == 1 {
                    carries += award
                        - share(gains[1], budget, gross).ok_or(err(13))?
                        - share(gains[3], budget, gross).ok_or(err(13))?;
                }
                let pos_at = group + pos * STEP;
                // Old credit stays funded. Only release the old lock if every
                // contributing lot in this owner group has cleared.
                if num(p, pos_at + 144) == 0
                    && (!(shared && pos == 1) || num(p, group + 3 * STEP + 144) == 0)
                {
                    set(p, pos_at + 192, 0);
                }
                add(p, pos_at + 176, award);
                add(p, pos_at + 192, award - unlocked);
                totals[0] += award;
                totals[1] += award - unlocked;
            }
        }
    }
    check!(left == [0, 0], 15);
    add(r, m + 192, totals[0]);
    add(r, m + 208, totals[1]);
    add(r, m + 224, r[a] as i128);
    add(r, m + 240, r[a + 1] as i128);
    add(r, m + 256, carries);
    add(r, m + 304, collected);
    check!(num(r, m + 192) <= budget, 15);
    bump(r, m + 288);
    if get(r, m + 288) == get(r, 56) {
        let residue = budget - num(r, m + 192);
        check!(
            residue < get(r, 600) as i128
                && num(r, m + 224) == num(r, m + 112)
                && num(r, m + 240) == num(r, m + 96)
                && num(r, m + 304) == num(r, m + 80),
            15
        );
        set(r, m + 272, residue);
        add(r, 208, -residue);
        add(r, 272, residue);
    }
    for j in 0..nrows(p) {
        let at = row(j);
        let q = num(p, at + 144);
        set(p, at, q);
        set(p, at + 16, q * num(r, m));
        set(p, at + 32, 0);
        set(p, at + 48, 0);
        set(p, at + 64, q * num(r, m + 16));
        for (now, prepared) in [(80, 160), (96, 176), (208, 192)] {
            set(p, at + now, num(p, at + prepared));
        }
    }
    bump(p, 56);
    put(p, 64, e);
    Ok(())
}
fn process(id: &Address, accounts: &mut [AccountView], d: &[u8]) -> ProgramResult {
    check!(!d.is_empty() && accounts.len() >= 2, 1);
    let (fixed, rest) = accounts.split_at_mut(2);
    check!(
        fixed[0].is_signer() && fixed[1].owned_by(id) && fixed[1].data_len() == ROOT,
        2
    );
    let actor = *fixed[0].address();
    let root = *fixed[1].address();
    let signed_root = fixed[1].is_signer();
    let mut r = fixed[1].try_borrow_mut()?;
    let op = d[0];
    if op == 0 {
        check!(get(&r, 0) == 0 && signed_root && d.len() == 25, 2);
        let n = get(d, 1);
        let insurance = get(d, 9);
        let cap = get(d, 17);
        check!(
            n > 0 && n <= 25000 && n % 4 == 0 && insurance <= 100000 && cap <= insurance,
            5
        );
        put(&mut r, 0, MAGIC);
        r[8..40].copy_from_slice(actor.as_ref());
        put(&mut r, 56, n.div_ceil(40));
        put(&mut r, 600, n);
        set(&mut r, 176, insurance as i128 * U);
        set(&mut r, 224, insurance as i128 * U);
        set(&mut r, 240, cap as i128 * U);
    } else {
        check!(get(&r, 0) == MAGIC, 2);
        if matches!(op, 1 | 2 | 4) {
            check!(&r[8..40] == actor.as_ref(), 2);
        }
        if op == 2 {
            quote(&mut r, &d[1..], Clock::get()?.slot)?;
        } else {
            check!(d.len() >= 9 && get(d, 1) == get(&r, 80), 7);
            if op != 1 && op != 7 {
                check!(
                    (get(&r, 64) == 1 || (op == 4 && get(&r, 64) == 2))
                        && Clock::get()?.slot <= get(&r, 88),
                    6
                );
            }
            if op == 6 {
                check!(rest.is_empty(), 1);
                seal(&mut r)?;
            } else {
                check!(!rest.is_empty() && rest.len() <= 4, 1);
                let rest_len = rest.len();
                for (k, v) in rest.iter_mut().enumerate() {
                    check!(
                        v.owned_by(id) && v.data_len() == SPACE && d.len() >= 11 + 2 * k,
                        2
                    );
                    let i = small(d, 9 + 2 * k) as usize;
                    check!(i < pages(&r), 4);
                    let key = *v.address();
                    let signed_page = v.is_signer();
                    let mut p = v.try_borrow_mut()?;
                    let b = base(i);
                    if op == 1 {
                        check!(signed_page && k == 0, 2);
                        register(&mut r, &mut p, i, &d[11..])?;
                        p[8..40].copy_from_slice(root.as_ref());
                        r[b..b + 32].copy_from_slice(key.as_ref());
                    } else {
                        check!(
                            &r[b..b + 32] == key.as_ref()
                                && get(&p, 0) == PAGE
                                && get(&p, 40) == i as u64
                                && &p[8..40] == root.as_ref(),
                            4
                        );
                        match op {
                            3 => scan(&mut r, &mut p, i)?,
                            4 => change(&mut r, &mut p, i, &d[11..])?,

                            7 => {
                                check!(d.len() == 17 + 2 * rest_len, 1);
                                normalize(&mut r, &mut p, i, get(d, 9 + 2 * rest_len))?
                            }
                            _ => return Err(err(1)),
                        }
                    }
                }
            }
        }
    }
    check_vault(&r)
}
