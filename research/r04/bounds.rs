//! Magnitudes for two same-side assignments at one mark. All amounts are atoms.
//! The post-exit admission test remains independent of the lot-count test.

#[kani::proof]
fn minimum_disposal() {
    let q = u16::from(kani::any::<u8>());
    let d = u16::from(kani::any::<u8>());
    let cap = u16::from(kani::any::<u8>());
    let x = u16::from(kani::any::<u8>());
    kani::assume(q > 0 && q <= cap && d > 0 && d <= cap && x <= q);
    let least = (q + d).saturating_sub(cap);
    assert!(least <= q);
    assert_eq!(q - x + d <= cap, x >= least);
    assert_eq!(q - x + x, q);
    kani::cover!(least > 0 && least < q && x == least);
    kani::cover!(least == q && x == q);
    kani::cover!(x < least);
}

#[kani::proof]
fn funded_capacity() {
    // A long sells at 99 against mark 100. IM 10%, stress 2, two bps rounded up.
    // Quantities up to 32 lots give a one-atom fee on a nonempty sale.
    let q = u16::from(kani::any::<u8>());
    let d = u16::from(kani::any::<u8>());
    let x = u16::from(kani::any::<u8>());
    let cash = u16::from(kani::any::<u8>());
    kani::assume(q > 0 && q <= 32 && d > 0 && d <= 32 && x > 0 && x <= q);
    kani::assume(cash >= q * 10 + 2);
    let after = q - x + d;
    let actual = cash >= 1 + x + 10 * after + 2;
    // Rearrange the eligibility test without subtracting unsigned shortfalls.
    assert_eq!(actual, cash + 9 * x >= 10 * (q + d) + 3);
    assert!(cash >= 1 + x + 10 * (q - x) + 2);
    kani::cover!(q == 9 && d == 5 && x == 4 && !actual);
    kani::cover!(q == 9 && d == 5 && x == 4 && actual);
    kani::cover!(after <= 10 && !actual);
}
