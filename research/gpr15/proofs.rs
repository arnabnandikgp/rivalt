//! Local mathematical obligations, checked independently of account parsing.
mod math;
use math::value;
#[kani::proof]
fn group_quota() {
    let needed = kani::any::<u8>();
    let earlier = kani::any::<u8>();
    let n = kani::any::<u8>();
    kani::assume(n <= 16 && earlier <= 160 - n && needed <= 160);
    let a = needed.saturating_sub(earlier);
    let b = needed.saturating_sub(earlier + n);
    assert_eq!(a - b, a.min(n));
    kani::cover!(b == 0 && a > 0 && a < n);
}

#[kani::proof]
fn disjoint_progress() {
    let seen = kani::any::<u16>();
    let i = kani::any::<u8>();
    let j = kani::any::<u8>();
    kani::assume(seen < 1024 && i < 10 && j < 10 && i != j);
    let a = 1u16 << i;
    let b = 1u16 << j;
    kani::assume(seen & (a | b) == 0);
    assert_eq!((seen | a) & b, 0);
    assert_eq!((seen | a) | b, (seen | b) | a);
    assert_eq!((seen | a) & a, a);
    assert_eq!(((seen | a) | b) == 1023, seen == 1023 - a - b);
    kani::cover!(seen | a | b == 1023);
}

#[kani::proof]
fn prefix_lifetime() {
    let epoch = u32::from(kani::any::<u16>());
    let old = u32::from(kani::any::<u16>());
    kani::assume(old > 0 && old <= epoch && epoch - old < 4);
    assert_ne!((epoch + 1) % 5, old % 5);
    assert_eq!((epoch + 1) % 4 == old % 4, epoch - old == 3);
    kani::cover!((epoch + 1) % 4 == old % 4);
}

#[kani::proof]
fn fixed_funding_affine() {
    let t = i128::from(kani::any::<i8>());
    let high = i128::from(kani::any::<i8>());
    let middle = i128::from(kani::any::<i8>());
    let d = i128::from(kani::any::<i8>());
    let c = i128::from(kani::any::<u8>());
    kani::assume(t.min(high) <= middle && middle <= t.max(high));
    let turn = d - d.clamp(0, c);
    let a = value(t, d, c);
    let b = value(high, d, c);
    let m = value(middle, d, c);
    kani::assume((t >= turn) == (high >= turn) && (a.gap > 0) == (b.gap > 0));
    let delta = middle - t;
    let gain = if t >= turn { delta } else { 0 };
    let gap = if a.gap > 0 { -delta } else { 0 };
    assert_eq!(m.gain, a.gain + gain);
    assert_eq!(m.gap, a.gap + gap);
    assert_eq!(m.take, a.take + gain - gap - delta);
    kani::cover!(delta != 0 && m.take != a.take && d > 0);
}

#[kani::proof]
fn moving_page_replacement() {
    let a = i32::from(kani::any::<i8>());
    let b = i32::from(kani::any::<i8>());
    let slope_a = i32::from(kani::any::<i8>());
    let slope_b = i32::from(kani::any::<i8>());
    let dx = i32::from(kani::any::<i8>());
    let dy = i32::from(kani::any::<i8>());
    kani::assume((-4..=4).contains(&slope_a) && (-4..=4).contains(&slope_b));
    kani::assume((-2..=2).contains(&dx) && (-2..=2).contains(&dy));
    let moved = a + b + (slope_a + slope_b) * dx;
    let other = moved - (a + slope_a * dx);
    assert_eq!(other + slope_b * dy, b + slope_b * (dx + dy));
    kani::cover!(dx < 0 && dy > 0 && slope_a != 0);
}

#[kani::proof]
fn ordered_retirement() {
    let total = kani::any::<u16>();
    let done = kani::any::<u16>();
    let incoming = kani::any::<u16>();
    let service = kani::any::<u16>();
    kani::assume(total > 0 && done < total);
    let pending = u32::from(total - done);
    let after_old = pending.saturating_sub(u32::from(service));
    let after_new = u32::from(incoming).saturating_sub(u32::from(service).saturating_sub(pending));
    assert_eq!(
        after_old + after_new,
        (pending + u32::from(incoming)).saturating_sub(u32::from(service))
    );
    assert_eq!(after_old == 0, service >= total - done);
    kani::cover!(after_old == 0 && after_new > 0);
}
