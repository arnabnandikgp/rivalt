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
const DIR: usize = 640;
const WIDTH: usize = 35;
const SUM: usize = 288;
const WORK: usize = 416;
const MAGIC: u64 = 130013;
const PAGE: u64 = 130014;
type Res<T> = Result<T, ProgramError>;
fn err(n: u32) -> ProgramError {
    ProgramError::Custom(13000 + n)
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
    check!(
        d.len() == 32 && get(r, 48) == get(r, 56) && get(r, 64) != 2,
        6
    );
    let px = get(d, 0) as i128;
    let funding = get(d, 8) as i64 as i128;
    let peer = get(d, 16) as i64 as i128;
    check!(
        (1000..=200000).contains(&px) && funding.abs() <= 10000 && peer.abs() <= 50000,
        5
    );
    check!(get(d, 24) == get(r, 80), 7);
    if get(r, 64) != 1 {
        bump(r, 72)
    }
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

#[derive(Clone, Copy)]
struct Term {
    q: i128,
    c: i128,
    flow: Flow,
    ready: bool,
}
#[inline(never)]
fn term(r: &[u8], p: &[u8], k: usize) -> Res<Term> {
    let at = row(k);
    let flags = get(p, at + 112);
    let q = num(p, at);
    let c = num(p, at + 80);
    let price = num(r, 96);
    let open = q * price - num(p, at + 16);
    let t = open + num(p, at + 32);
    let d = q * num(r, 112) - num(p, at + 64) - num(p, at + 48);
    let flow = value(t, d, c);
    let health = c + t - d;
    // Cross wallet with one external leg, independently margined opposite.
    // Reject a peer debit or a cross deficit rather than allocate its cash twice.
    if flags == 2 {
        check!(
            num(r, 128) >= 0
                && flow.gap == 0
                && 20 * (health + num(r, 128)) > q.abs() * price + 100 * U + num(r, 128),
            14
        )
    }
    if flags == 1 {
        check!(flow.gap == 0, 14)
    }
    let ready = flags & 3 == 0 && open >= 0 && 20 * health > q.abs() * price;
    Ok(Term { q, c, flow, ready })
}

#[inline(never)]
fn scan(r: &mut [u8], p: &mut [u8], i: usize) -> ProgramResult {
    let h = base(i) + 32;
    check!(r[h] == 1, 8);
    let mut sum = [0i128; 8];
    for j in 0..nrows(p) {
        let x = term(r, p, j)?;
        sum[0] += x.flow.gain;
        sum[1] += x.flow.gap;
        sum[2] += x.flow.take;
        if x.q != 0 {
            let side = usize::from(x.q < 0);
            if x.flow.gap > 0 {
                sum[3 + side] += x.q.abs()
            } else if x.ready {
                sum[5 + side] += x.q.abs()
            }
        }
        if get(p, row(j) + 120) != 0 {
            sum[7] += 1
        }
    }
    for (j, v) in sum.iter().enumerate() {
        set(p, 80 + 16 * j, *v);
        add(r, SUM + 16 * j, *v);
    }
    r[h] = 2;
    r[h + 1] = sum[5] as u8;
    r[h + 2] = sum[6] as u8;
    put(r, 144, get(r, 144) - 1);
    Ok(())
}

#[inline(never)]
fn change(r: &mut [u8], p: &mut [u8], i: usize, d: &[u8]) -> ProgramResult {
    check!(
        d.len() == 11 && (d[0] as usize) < nrows(p) && get(d, 3) == get(p, 56),
        7
    );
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
        _ => return Err(err(1)),
    }
    bump(p, 56);
    bump(r, 168);
    let h = base(i) + 32;
    if r[h] >= 2 {
        for j in 0..8 {
            add(r, SUM + 16 * j, -num(p, 80 + 16 * j));
        }
        r[h] = 1;
        bump(r, 144);
    }
    if get(r, 152) > 0 {
        // A new global denominator or age prefix invalidates all proposed plans.
        for j in 0..pages(r) {
            let at = base(j) + 32;
            if r[at] == 3 {
                r[at] = 2;
            }
        }
        put(r, 152, 0);
        r[WORK..576].fill(0);
    }
    Ok(())
}

#[inline(never)]
fn plan(r: &mut [u8], p: &mut [u8], i: usize) -> ProgramResult {
    let h = base(i) + 32;
    check!(get(r, 144) == 0 && r[h] == 2, 8);
    let gross = num(r, SUM);
    let gap = num(r, SUM + 16);
    let taken = num(r, SUM + 32);
    check!(num(r, SUM + 112) == 0, 9);
    check!(gap > 0 && gross == gap + taken, 10);
    let draw = gap.min(num(r, 224)).min(num(r, 240));
    let budget = taken + draw;
    check!(budget < gross, 10); // Fully funded cases stay on the ordinary path.
    let need = [num(r, SUM + 64), num(r, SUM + 48)];
    check!(
        need[0] <= num(r, SUM + 80) && need[1] <= num(r, SUM + 96),
        11
    );
    let mut ahead = [0i128; 2];
    for j in 0..i {
        let b = base(j);
        ahead[0] += r[b + 33] as i128;
        ahead[1] += r[b + 34] as i128;
    }
    let mut gains = [0i128; 4];
    let mut clear = [0i128; 4];
    let mut totals = [0i128; 7];
    let mut carries = 0i128;
    for j in 0..nrows(p) {
        let at = row(j);
        let x = term(r, p, j)?;
        let side = usize::from(x.q < 0);
        let size = x.q.abs();
        let closed = if x.flow.gap > 0 {
            size
        } else if x.ready {
            let used = reduce(need[side], ahead[side], size);
            ahead[side] += size;
            totals[2 + side] += used;
            used
        } else {
            0
        };
        let left = size - closed;
        let c = x.c - x.flow.take;
        let next = if x.q < 0 { -left } else { left };
        let peer = if get(p, at + 112) == 2 {
            100 * U + num(r, 128)
        } else {
            0
        };
        check!(
            (left == 0 && peer == 0) || 20 * c > left * num(r, 96) + peer,
            12
        );
        set(p, at + 144, next);
        set(p, at + 160, c);
        set(p, at + 176, num(p, at + 96));
        set(p, at + 192, num(p, at + 208));
        totals[4] += next;
        totals[5] += c;
        totals[6] += 1;
        let m = j % 4;
        gains[m] = x.flow.gain;
        clear[m] = cleared(x.flow.gain, size, left);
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
    for (j, v) in totals.iter().enumerate() {
        add(r, WORK + 16 * j, *v);
    }
    set(r, 528, budget);
    set(r, 544, draw);
    add(r, 560, carries);
    r[h] = 3;
    bump(r, 152);
    Ok(())
}

fn seal(r: &mut [u8]) -> ProgramResult {
    check!(get(r, 144) == 0 && get(r, 152) == get(r, 56), 8);
    let gross = num(r, SUM);
    let gap = num(r, SUM + 16);
    let paid = num(r, SUM + 32);
    let awards = num(r, WORK);
    let draw = num(r, 544);
    let dust = paid + draw - awards;
    check!(
        num(r, WORK + 32) == num(r, SUM + 64)
            && num(r, WORK + 48) == num(r, SUM + 48)
            && num(r, WORK + 64) == 0
            && num(r, WORK + 80) == num(r, 192) - paid
            && num(r, WORK + 96) == get(r, 600) as i128,
        15
    );
    check!(
        dust >= 0
            && dust < get(r, 600) as i128
            && gross == paid + gap
            && draw - gap + (gross - awards) - dust == 0,
        15
    );
    add(r, 192, -paid);
    add(r, 208, awards);
    add(r, 224, -draw);
    add(r, 240, -draw);
    add(r, 272, dust);
    put(r, 64, 2);
    Ok(())
}
fn project(r: &mut [u8], p: &mut [u8], i: usize) -> ProgramResult {
    check!(get(r, 64) == 2 && r[base(i) + 32] == 3, 8);
    for j in 0..nrows(p) {
        let at = row(j);
        let q = num(p, at + 144);
        set(p, at, q);
        set(p, at + 16, q * num(r, 96));
        set(p, at + 32, 0);
        set(p, at + 48, 0);
        set(p, at + 64, q * num(r, 112));
        for (now, prepared) in [(80, 160), (96, 176), (208, 192)] {
            set(p, at + now, num(p, at + prepared));
        }
    }
    bump(p, 56);
    r[base(i) + 32] = 4;
    bump(r, 160);
    if get(r, 160) == get(r, 56) {
        put(r, 64, 3);
    }
    Ok(())
}
fn process(id: &Address, accounts: &mut [AccountView], d: &[u8]) -> ProgramResult {
    check!(!d.is_empty() && accounts.len() >= 2, 1);
    let (fixed, rest) = accounts.split_at_mut(2);
    check!(
        fixed[0].is_signer() && fixed[1].owned_by(id) && fixed[1].data_len() == SPACE,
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
            n > 0 && n <= 10000 && n % 4 == 0 && insurance <= 100000 && cap <= insurance,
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
                check!(get(&r, 64) == 1 && Clock::get()?.slot <= get(&r, 88), 6);
            }
            if op == 6 {
                check!(rest.is_empty(), 1);
                seal(&mut r)?;
            } else {
                check!(!rest.is_empty() && rest.len() <= 4, 1);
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
                            5 => plan(&mut r, &mut p, i)?,
                            7 => project(&mut r, &mut p, i)?,
                            _ => return Err(err(1)),
                        }
                    }
                }
            }
        }
    }
    check_vault(&r)
}
