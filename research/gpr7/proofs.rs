//! Whole-atom lemmas for the GPR7 signed bands. These do not prove the adapter.
#[kani::proof]
fn debits_keep_their_cell() {
    let c: u8 = kani::any();
    let c = i32::from(c);
    let k = 120 - c;
    kani::assume(123 <= 2 * k && 2 * k < 164);
    kani::cover!(k == 62, "lowest integral key");
    kani::cover!(k == 81, "highest integral key");
    let after = c - 32;
    assert!(20 * after > 88);
    assert_eq!(88 - after, k);
}

// Arbitrary member and the rest of the cell. All K are integral because
// sum(cash) = sum(floor(cash)) and each cash remainder is nonnegative.
#[kani::proof]
fn winner_at_extremum() {
    let (k, count, others): (u8, u32, u64) = kani::any();
    let (key, n, sum) = (i64::from(k), i64::from(count), others as i64);
    kani::assume(n >= 1 && sum >= 0 && sum <= 143 * (n - 1));
    kani::assume(246 <= 2 * key && 2 * key < 287);
    kani::assume(key + sum == 143 * n);
    kani::cover!(n == 1, "singleton");
    kani::cover!(count == u32::MAX, "maximum count");
    let cash = key - 120;
    let next = 88 + cash + 24;
    assert_eq!((cash, next), (23, 135));
    assert!(246 <= next * 2 && next * 2 < 287);
    assert!(20 * cash > 88);
}

// G2 may record another deficit but never spend an exclusive G1 allocation.
// Arithmetic partition only. Account authorization is tested on the bank.
#[kani::proof]
fn owner_claim_disjoint() {
    let (old_flat, old_lock, new, other): (u32, u32, u32, u32) = kani::any();
    let (a, b, x, y) = (
        u64::from(old_flat),
        u64::from(old_lock),
        u64::from(new),
        u64::from(other),
    );
    kani::assume(a > 0 && b > 0);
    kani::cover!(a == 3 && b == 3000 && x == 0, "G1 pending sibling");
    kani::cover!(x > a, "G2 also funded");
    let bank = a + b + x + y;
    let after = bank - a;
    assert_eq!(after - b - x, y);
    assert_eq!(bank - x - a, after - x);
}
