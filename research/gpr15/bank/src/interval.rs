//! Exact fixed-index price updates within one tested classification interval.
use super::*;

// Same classifications at the two endpoints imply affine gain, loss and collection.
// A change of funding or peer requires a fresh review.
#[inline(never)]
fn classify(x: &Position, price: i128, index: i128, peer: i128) -> Res<(u8, i128)> {
    let t = x.credit + x.q * price - x.basis;
    let d = x.q * index - x.checkpoint;
    let y = t - d + d.clamp(0, x.c);
    let f = value(t, d, x.c);
    let extra = if x.kind == 2 { 100 * U + peer } else { 0 };
    let size = x.q.abs();
    let health = 20 * (x.c + t - d + if x.kind == 2 { peer } else { 0 }) > size * price + extra;
    if x.kind == 2 {
        check!(peer >= 0 && health && f.gap == 0, 21);
    }
    if x.kind == 1 {
        check!(f.gap == 0, 21);
    }
    let min = minimum(size, x.c - f.take, price, extra).unwrap_or(5);
    let bits = u8::from(y >= 0)
        | (u8::from(f.gap > 0) << 1)
        | (u8::from(x.q * price >= x.basis) << 2)
        | (u8::from(health) << 3);
    Ok((bits, min))
}
pub fn slope(x: &Position, r: &[u8], s: &mut [i128; 3]) -> ProgramResult {
    let a = classify(x, num(r, 448), num(r, 112), num(r, 128))?;
    let b = classify(x, num(r, 464), num(r, 112), num(r, 128))?;
    check!(a == b, 21);
    if a.0 & 1 != 0 {
        s[0] += x.q;
    } else if a.0 & 2 != 0 {
        s[1] -= x.q;
    } else {
        s[2] -= x.q;
    }
    Ok(())
}
pub fn start(r: &mut [u8], d: &[u8], slot: u64) -> ProgramResult {
    check!(d.len() == 41, 1);
    quote(r, &d[1..33], slot)?;
    let lo = num(r, 96);
    let hi = get(d, 33) as i128 * M;
    check!(hi >= lo && hi <= 200 * U, 21);
    set(r, 448, lo);
    set(r, 464, hi);
    Ok(())
}
// Retain the original freshness deadline. Every update advances the revision.
pub fn move_to(r: &mut [u8], d: &[u8], slot: u64) -> ProgramResult {
    check!(
        d.len() == 17 && get(r, 64) == 1 && get(d, 1) == get(r, 80) && slot <= get(r, 88),
        7
    );
    let price = get(d, 9) as i128 * M;
    check!(
        num(r, 448) > 0 && price >= num(r, 448) && price <= num(r, 464),
        21
    );
    let delta = price - num(r, 96);
    for j in 0..3 {
        add(r, SUM + 16 * j, delta * num(r, 480 + 16 * j));
    }
    set(r, 96, price);
    bump(r, 80);
    Ok(())
}
pub fn save(r: &mut [u8], p: &mut [u8], s: [i128; 3]) {
    set(p, 9440, num(r, 96));
    for (j, v) in s.into_iter().enumerate() {
        set(p, 9456 + 16 * j, v);
        add(r, 480 + 16 * j, v);
    }
}
pub fn remove(r: &mut [u8], p: &[u8]) {
    let delta = num(r, 96) - num(p, 9440);
    for j in 0..3 {
        let slope = num(p, 9456 + 16 * j);
        add(r, SUM + 16 * j, -delta * slope);
        add(r, 480 + 16 * j, -slope);
    }
}
