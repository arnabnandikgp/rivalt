mod partition;
use partition::*;

// Independently authenticated rows must be distinct and outside the class.
// One explicit pivot may be present in a short cell.
#[kani::proof]
fn no_omission() {
    let members: u32 = kani::any();
    let lower: u32 = kani::any();
    let true_members: u32 = kani::any();
    let supplied: u32 = kani::any();
    kani::assume(supplied <= LIMIT as u32 + 1 && supplied <= members);
    kani::assume(lower <= true_members && true_members <= members - supplied);
    if covers(members, lower, supplied) {
        assert_eq!(true_members, lower);
        assert_eq!(members - true_members, supplied);
        kani::cover!(members == 10000 && supplied == 7);
    }
}

#[kani::proof]
fn addition_never_wraps() {
    let members: u32 = kani::any();
    let lower: u32 = kani::any();
    let supplied: u32 = kani::any();
    assert_eq!(
        covers(members, lower, supplied),
        u64::from(members) == u64::from(lower) + u64::from(supplied)
    );
    kani::cover!(members == 0 && lower == u32::MAX && supplied == 1);
}

#[kani::proof]
fn funded_increment() {
    let count = i128::from(kani::any::<u32>());
    let higher = i128::from(kani::any::<u8>());
    let double = i128::from(kani::any::<bool>());
    kani::assume(count > 0 && count <= 100000);
    kani::assume(higher <= 3 * (count - double) && higher <= 18);
    let base = 23 * count - double;
    let result = bump_cash(base, higher, count).unwrap();
    assert_eq!(result - base, higher);
    // At the highest integer cut of 57, each long still owes 31 per lot.
    assert!(result < (88 - 57) * (count + double));
    kani::cover!(higher == 18 && count == 7 && double == 1);
}

// Reduce the floor comparison modulo the denominator. Check both sides of
// the threshold with a bounded pool. General identity in CONTRACT.md.
#[kani::proof]
fn same_owner_floor() {
    let pool = i128::from(kani::any::<u8>());
    let lots = i128::from(kani::any::<u8>());
    kani::assume(lots > 0);
    assert_eq!(
        exact_pair(pool, lots),
        2 * (pool / lots) == (2 * pool) / lots
    );
    kani::cover!(pool == 5 && lots == 3 && !exact_pair(pool, lots));
    kani::cover!(pool == 4 && lots == 3 && exact_pair(pool, lots));
}
