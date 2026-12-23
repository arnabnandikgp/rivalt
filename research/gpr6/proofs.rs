//! Bounded whole-atom arithmetic lemmas, independent of the account adapter.
//! q is positive, W = B - cash. Multiply by two for the half-atom tick.
#[kani::proof]
fn affordable_without_member_scan() {
    let (lots, basis, cash, price): (u8, u16, u16, u8) = kani::any();
    kani::assume(lots == 1 || lots == 2);
    kani::assume((88..100).contains(&price));
    let (q, b, c, p) = (lots as i32, basis as i32, cash as i32, price as i32);
    let w = b - c;
    kani::assume(b >= 100 * q);
    kani::assume(123 * q <= 2 * w && w < 82 * q);
    let loss = b - q * p;
    let after = c - loss;
    kani::cover!(q == 2 && w == 123 && p == 88, "lower endpoint");
    kani::cover!(q == 1 && w == 81 && p == 88, "just below upper endpoint");
    assert!(loss > 0 && loss < c);
    assert_eq!(q * p - after, w);
    assert!(20 * after > q * p);
}

// Two subtrees with signed W. Take each exact marked notional qP as
// input. This checks composition after pricing, not multiplication.
#[kani::proof]
fn compose() {
    let (a, b, ca, cb, wa, wb): (u32, u32, u32, u32, i32, i32) = kani::any();
    let (x, y) = (a as i64, b as i64);
    let (u, v) = (wa as i64, wb as i64);
    let (c, d) = (ca as i64, cb as i64);
    kani::assume(x > 0 && y > 0);
    let left = x - u;
    let right = y - v;
    kani::assume(0 < left && left < c && 0 < right && right < d);
    let cash = (x + y) - (u + v);
    kani::cover!(left != right && c != d, "different funded subtrees");
    assert_eq!(cash, left + right);
    assert_eq!(c + d - cash, (c - left) + (d - right));
}

// The effective value of the old row must be read *net* of its frozen
// obligation. Replacing the stored components cannot change later equity.
#[kani::proof]
fn normalize_at_another_mark() {
    let (b, c, q, p, new, index): (u16, u16, u8, u8, u8, i8) = kani::any();
    kani::assume(q == 1 || q == 2);
    let (q, b, c, p) = (q as i32, b as i32, c as i32, p as i32);
    let m = new as i32 - index as i32;
    let debit = b - q * p;
    kani::assume(debit > 0 && debit < c);
    kani::cover!(m > p, "later rebound");
    kani::cover!(m < p && index != 0, "lower coordinate");
    assert_eq!(c + q * m - b, (c - debit) + q * m - q * p);
}
