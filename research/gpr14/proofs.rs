mod math;
use math::*;

#[kani::proof]
#[kani::unwind(7)]
fn maintenance_minimum() {
    let q = i128::from(kani::any::<u8>() & 7);
    let k = i128::from(kani::any::<u8>() & 7);
    let c = i128::from(kani::any::<u8>());
    let price = i128::from(kani::any::<u8>());
    let peer = i128::from(kani::any::<u8>());
    kani::assume(q <= 4 && k <= q && price >= 1);
    let m = minimum(q, c, price, peer);
    let funded = (q == k && peer == 0) || 20 * c > (q - k) * price + peer;
    assert_eq!(funded, m.is_some_and(|v| v <= k));
    kani::cover!(m == Some(2) && k == 2 && q == 4);
    kani::cover!(m.is_none() && c > 0);
}

#[kani::proof]
fn local_prefix() {
    let need = i128::from(kani::any::<u16>());
    let older = i128::from(kani::any::<u16>());
    let first = i128::from(kani::any::<u8>());
    let second = i128::from(kani::any::<u8>());
    let min1 = i128::from(kani::any::<u8>());
    let min2 = i128::from(kani::any::<u8>());
    kani::assume(first + second <= 160 && min1 <= first && min2 <= second);
    let local = reduce(need, older, first + second);
    let used = reduce(local, 0, first);
    let next = reduce(local - used, 0, second);
    assert_eq!(used + next, local);
    assert_eq!(next, reduce(need, older + first, second));
    let floor = if min2 > 0 { first + min2 } else { min1 };
    assert_eq!(local >= floor, used >= min1 && next >= min2);
    kani::cover!(min2 > 0 && next == min2 && next < second);
}

#[kani::proof]
fn pool_suffices() {
    let g = i128::from(kani::any::<u8>() & 15);
    let p = i128::from(kani::any::<u8>() & 15);
    let a = i128::from(kani::any::<u8>() & 15);
    kani::assume(g > 0 && p < g && a <= g);
    let first = share(a, p, g).unwrap();
    let last = share(g - a, p, g).unwrap();
    assert!(p - first >= last && p - first - last <= 1);
    kani::cover!(p - first - last == 1 && first > 0 && last > 0);
}

#[kani::proof]
fn history_window() {
    // Positions normalize consecutive epochs. A fifth write must not overwrite
    // an outstanding slot. Epoch arithmetic is bounded here to avoid wrap.
    let latest = u32::from(kani::any::<u16>());
    let applied = u32::from(kani::any::<u16>());
    let wanted = u32::from(kani::any::<u16>());
    kani::assume(applied <= latest && latest - applied <= 4);
    kani::assume(applied < wanted && wanted <= latest);
    let collision = (wanted - 1) % 4 == latest % 4;
    assert_eq!(collision, latest - applied == 4 && wanted == applied + 1);
    kani::cover!(collision && wanted == 1 && latest == 4);
}

#[kani::proof]
fn cash_reconciliation() {
    let t = i128::from(kani::any::<i16>());
    let d = i128::from(kani::any::<i16>());
    let c = i128::from(kani::any::<u16>());
    let f = value(t, d, c);
    assert_eq!(t - d, f.gain - f.gap - f.take);
    assert!(0 <= f.take && f.take <= c);
    assert!(f.gap == 0 || f.take == c);
    kani::cover!(f.gap > 0 && c > 0 && d > 0);
}
