//! Bounded arithmetic only. Ordered intervals are half-open at the upper end.
#[kani::proof]
fn gap_is_sum_only_on_the_negative_side() {
    // Signed G2 mark 55, arbitrary half-atom aggregate coefficients.
    let (a, b, qa, qb): (u32, u32, u16, u16) = kani::any();
    let (a, b, qa, qb) = (i64::from(a), i64::from(b), i64::from(qa), i64::from(qb));
    kani::assume(
        qa > 0 && qb > 0 && a >= 123 * qa && b >= 123 * qb && a < 164 * qa && b < 164 * qb,
    );
    kani::cover!(
        a == 130 && qa == 1 && b == 308 && qb == 2,
        "mixed long sizes"
    );
    kani::cover!(qa == 65535 && qb == 65535, "two large cells");
    let ea = qa * 110 - a;
    let eb = qb * 110 - b;
    let d = a + b - (qa + qb) * 110;
    assert!(ea < 0 && eb < 0 && d == -ea - eb);
}

#[kani::proof]
fn deferred_member_once() {
    let cash = i32::from(kani::any::<u8>());
    let old_key = 120 - cash;
    kani::assume(123 <= 2 * old_key && 2 * old_key < 164);
    let projected = cash - 32;
    let gap = 88 - 55 - projected;
    kani::cover!(cash == 55, "original case");
    kani::cover!(old_key == 81, "high boundary");
    assert!(projected > 0 && gap > 0);
    assert_eq!(gap, old_key - 55);
    assert_eq!(cash + gap, (120 - 88) + (88 - 55));
}

#[kani::proof]
fn lazy_bounds_contain_winner() {
    // t is loss in sixteenths. d is signed claim per signed lot.
    let (l, h, d, a, b, k, t): (i8, i8, i8, i8, i8, i8, u8) = kani::any();
    let (l, h, d, a, b, k, t) = (
        i32::from(l),
        i32::from(h),
        i32::from(d),
        i32::from(a),
        i32::from(b),
        i32::from(k),
        i32::from(t),
    );
    kani::assume(l <= d && d <= h && a <= k && k <= b && t <= 16);
    kani::cover!(d < 0 && t > 0, "short");
    kani::cover!(d > 0 && t == 16, "long total loss");
    let next = 16 * k + t * d;
    assert!(16 * a + t * l <= next && next <= 16 * b + t * h);
}

#[kani::proof]
fn retained_reserves_are_exclusive() {
    let (g1, g2, free, request, loss): (u16, u16, u16, u16, u16) = kani::any();
    let (g1, g2, free, r, d) = (
        u32::from(g1),
        u32::from(g2),
        u32::from(free),
        u32::from(request),
        u32::from(loss),
    );
    kani::assume(r <= g1 && d <= free);
    kani::cover!(
        g1 == 9003 && r == 3 && g2 > 0 && free == d,
        "cash exhausted after old payout"
    );
    assert_eq!(g1 + g2 + free - r - d, (g1 - r) + g2 + (free - d));
    assert!(g1 + g2 + free - r - d >= g2);
}
