//! Four-row ownership groups. A five-slot prefix ring also holds the open review.
use super::*;

const ACC: usize = 9344;
const RISK: usize = 9504;
pub fn prefix(e: u64, g: usize) -> usize {
    9216 + 22 * (e % 5) as usize + 2 * g
}
pub fn done(p: &[u8], g: usize) -> bool {
    get(p, 72) & (1 << g) != 0
}
pub fn current(r: &[u8], p: &[u8], j: usize) -> bool {
    get(p, 64) + u64::from(done(p, j / 4)) == get(r, 608)
}
fn rem(r: &[u8], p: &[u8], i: usize, e: u64, g: usize) -> [u8; 2] {
    let a = quota(i, e);
    let b = prefix(e, g);
    [r[a].saturating_sub(p[b]), r[a + 1].saturating_sub(p[b + 1])]
}
// Skip a physically applied group when reconstructing virtual quantities.
pub fn skip(r: &[u8], p: &[u8], i: usize, e: u64, g: usize, left: &mut [u8; 2]) -> ProgramResult {
    check!(*left == rem(r, p, i, e, g), 15);
    *left = rem(r, p, i, e, g + 1);
    Ok(())
}
fn award(g: i128, b: i128, d: i128) -> Res<i128> {
    if g == 0 {
        return Ok(0);
    }
    share(g, b, d).ok_or(err(13))
}
#[inline(never)]
fn apply(r: &[u8], p: &mut [u8], i: usize, e: u64, first: usize, end: usize) -> ProgramResult {
    check!(
        e == get(p, 64) + 1 && e <= get(r, 608) && first < end && end <= nrows(p) / 4,
        16
    );
    let mask = ((1u64 << (end - first)) - 1) << first;
    check!(get(p, 72) & mask == 0, 16);
    let m = hist(e);
    check!(get(r, m + 296) == e, 16);
    let gross = num(r, m + 48);
    let budget = num(r, m + 160);
    let mut left = rem(r, p, i, e, first);
    let initial = left;
    let mut gains = [0i128; 4];
    let mut clear = [0i128; 4];
    let mut totals = [0i128; 6];
    for g in first..end {
        let group = row(4 * g);
        for j in 0..4 {
            let at = group + STEP * j;
            let mut x = Position::read(p, at);
            let c = x.c;
            (gains[j], clear[j]) = advance(r, m, &mut x, &mut left)?;
            totals[5] += c - x.c;
            set(p, at, x.q);
            set(p, at + 16, x.basis);
            set(p, at + 32, 0);
            set(p, at + 48, 0);
            set(p, at + 64, x.checkpoint);
            set(p, at + 80, x.c);
            set(p, at + 144, x.q);
            set(p, at + 160, x.c);
        }
        let joint = get(p, group + STEP + 112) == 4;
        for j in 0..4 {
            let at = group + STEP * j;
            if !joint || j != 3 {
                let pair = joint && j == 1;
                let face = gains[j] + if pair { gains[3] } else { 0 };
                let free = clear[j] + if pair { clear[3] } else { 0 };
                let a = award(face, budget, gross)?;
                let locked = if face == free {
                    0
                } else {
                    a - award(free, budget, gross)?
                };
                if pair {
                    totals[4] +=
                        a - award(gains[1], budget, gross)? - award(gains[3], budget, gross)?;
                }
                if num(p, at) == 0 && (!pair || num(p, group + 3 * STEP) == 0) {
                    set(p, at + 208, 0);
                }
                add(p, at + 96, a);
                add(p, at + 208, locked);
                totals[0] += a;
                totals[1] += locked;
            }
            set(p, at + 176, num(p, at + 96));
            set(p, at + 192, num(p, at + 208));
        }
    }
    check!(left == rem(r, p, i, e, end), 15);
    totals[2] = (initial[0] - left[0]) as i128;
    totals[3] = (initial[1] - left[1]) as i128;
    for (k, v) in totals.iter().enumerate() {
        add(p, ACC + 16 * k, *v);
    }
    put(p, 72, get(p, 72) | mask);
    bump(p, 56);
    Ok(())
}
// The only phase of application that must write the common market record.
#[inline(never)]
pub fn finish(r: &mut [u8], p: &mut [u8], i: usize, e: u64) -> ProgramResult {
    check!(e == get(p, 64) + 1 && e <= get(r, 608), 16);
    let n = nrows(p) / 4;
    let mut j = 0;
    while j < n {
        if done(p, j) {
            j += 1;
            continue;
        }
        let first = j;
        while j < n && !done(p, j) {
            j += 1;
        }
        apply(r, p, i, e, first, j)?;
    }
    let m = hist(e);
    check!(get(p, 72) == (1 << n) - 1 && get(r, m + 296) == e, 16);
    for side in 0..2 {
        check!(
            num(p, ACC + 32 + 16 * side) == r[quota(i, e) + side] as i128,
            15
        );
    }
    for (k, off) in [192, 208, 224, 240, 256, 304].iter().enumerate() {
        add(r, m + off, num(p, ACC + 16 * k));
    }
    let budget = num(r, m + 160);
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
    p[ACC..ACC + 96].fill(0);
    put(p, 72, 0);
    put(p, 64, e);
    Ok(())
}

// Refresh a revision-bound page bitmap at the current review inputs, including inactive rows.
// No margin mutations or liquidation authority. An absent or outdated stamp means pending.
#[inline(never)]
fn risk(r: &[u8], p: &mut [u8], i: usize) -> ProgramResult {
    check!(get(r, 64) == 1 && Clock::get()?.slot <= get(r, 88), 6);
    let last = get(r, 608);
    let first = get(p, 64) + 1;
    let mut map = 0u64;
    let mut left = [[0u8; 2]; WINDOW];
    for e in first..=last {
        left[(e - first) as usize] = rem(r, p, i, e, 0);
    }
    for j in 0..nrows(p) {
        let mut x = Position::read(p, row(j));
        for e in first..=last {
            let l = &mut left[(e - first) as usize];
            if e == first && done(p, j / 4) {
                if j % 4 == 0 {
                    skip(r, p, i, e, j / 4, l)?;
                }
            } else {
                advance(r, hist(e), &mut x, l)?;
            }
        }
        let px = num(r, 96);
        let h = x.c + x.credit + x.q * (px - num(r, 112)) - x.basis + x.checkpoint;
        let peer = if x.kind == 2 { num(r, 128) } else { 0 };
        let extra = if x.kind == 2 { 100 * U + peer } else { 0 };
        if x.q != 0 && 20 * (h + peer) <= x.q.abs() * px + extra {
            map |= 1 << j;
        }
    }
    check!(left == [[0; 2]; WINDOW], 15);
    put(p, RISK, map);
    put(p, RISK + 8, get(r, 80));
    put(p, RISK + 16, last);
    put(p, RISK + 24, get(p, 56));
    set(p, RISK + 32, num(r, 96));
    Ok(())
}

#[inline(never)]
pub fn parallel(id: &Address, accounts: &mut [AccountView], d: &[u8]) -> ProgramResult {
    let (fixed, rest) = accounts.split_at_mut(2);
    check!(
        rest.len() == 1 && d.len() == if d[0] == 11 { 21 } else { 11 },
        1
    );
    let root = *fixed[1].address();
    let r = fixed[1].try_borrow()?;
    let v = &mut rest[0];
    let i = small(d, 9) as usize;
    check!(get(&r, 0) == MAGIC && get(d, 1) == get(&r, 80), 7);
    check!(
        v.owned_by(id)
            && v.data_len() == SPACE
            && i < pages(&r)
            && &r[base(i)..base(i) + 32] == v.address().as_ref(),
        4
    );
    let mut p = v.try_borrow_mut()?;
    check!(
        get(&p, 0) == PAGE && get(&p, 40) == i as u64 && &p[8..40] == root.as_ref(),
        4
    );
    if d[0] == 11 {
        let first = d[19] as usize;
        apply(&r, &mut p, i, get(d, 11), first, first + d[20] as usize)
    } else {
        risk(&r, &mut p, i)
    }
}
