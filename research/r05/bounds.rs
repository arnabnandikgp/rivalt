//! Necessary properties of a frozen register and simultaneously funded claims.
//! The VM must still establish membership, uniqueness, custody and a single snapshot.

#[kani::proof]
fn complete_set() {
    // Universe of 24 possible record IDs. Each bit already represents a unique ID.
    let registered: u32 = kani::any();
    let supplied: u32 = kani::any();
    kani::assume(registered < (1 << 24));
    kani::assume(supplied & !registered == 0);
    kani::assume(supplied.count_ones() == registered.count_ones());
    assert_eq!(supplied, registered);
}

#[kani::proof]
fn payout_step() {
    // Pick any creditor. All other claims stay intact after any valid partial payment.
    let face = u128::from(kani::any::<u64>());
    let amount = u128::from(kani::any::<u64>());
    let others: u128 = kani::any();
    kani::assume(others <= 23 * u128::from(u64::MAX));
    kani::assume(amount <= face);
    let pool = face + others;
    let remaining = pool - amount;
    assert!(remaining >= others);
    assert_eq!(remaining, (face - amount) + others);
    assert_eq!(remaining == 0, face == amount && others == 0);
}
