//! Finite arithmetic lemmas only. Include the actual match and allocation functions.
include!("math.rs");

#[kani::proof]
fn match_or_hold() {
    let (q, o, r): (u16, u16, u16) = kani::any();
    let (q, o, r) = (i128::from(q), i128::from(o), i128::from(r));
    if let Some((a, b)) = oldest_first(q, o, r) {
        kani::cover!(a > 0 && b > 0 && b < r, "partial new tier");
        kani::cover!(b == 0 && a < o, "only old tier");
        assert!(a + b == q && a <= o && b <= r && (b == 0 || a == o));
        assert_eq!(q - o - r, (q - q) - (o - a) - (r - b));
    } else {
        kani::cover!(q > o + r && o > 0, "insufficient eligible exposure");
        assert!(q == 0 || q > o + r);
    }
}

#[kani::proof]
fn sole_partially_closed_owner() {
    // Finite two-tier 3 + 17 lot example. No assumptions on the cash split.
    let amount: u8 = kani::any();
    let pool = i128::from(amount);
    if let Some((each, big, locked, dust)) = apportion(pool, 3, 17) {
        kani::cover!(dust > 0 && locked > each, "indivisible remainder");
        kani::cover!(dust == 0, "exact division");
        assert_eq!(3 * each + big + dust, pool);
        assert!(each * 20 <= pool && (each + 1) * 20 > pool);
        assert!(big * 20 <= pool * 17 && (big + 1) * 20 > pool * 17);
        assert!(locked * 17 >= big && (locked - 1) * 17 < big);
        assert!((0..=3).contains(&dust));
    } else {
        assert!(pool < 20);
    }
}
#[kani::proof]
fn protected_awards() {
    let (old, new, p): (u16, u16, u16) = kani::any();
    let (o, n, p) = (u32::from(old), u32::from(new), u32::from(p));
    kani::assume(p > 0 && p <= o + n);
    let prior = p.min(o);
    let after = o + n - p;
    let remaining = after.saturating_sub(n);
    kani::cover!(p > o && o > 0 && after > 0, "spans two awards");
    kani::cover!(p < o, "partial prior payout");
    assert!(p - prior <= n);
    assert_eq!(remaining, o - prior);
    assert_eq!(after - remaining, n - (p - prior));
}

#[kani::proof]
fn settled_journal() {
    let (face, resource, dust, old): (u16, u16, u16, u16) = kani::any();
    let (f, s, d, g) = (
        i64::from(face),
        i64::from(resource),
        i64::from(dust),
        i64::from(old),
    );
    kani::assume(f > s && s > d);
    let cut = f - (s - d);
    let loss = f - s;
    kani::cover!(g > s && d > 0, "larger prior budget");
    assert_eq!(cut - loss - d, 0);
    assert_eq!(g + f - cut + d, g + s);
}
