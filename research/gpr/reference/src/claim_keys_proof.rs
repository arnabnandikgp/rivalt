//! Bounded integer checks for the claim and equity coordinates used by the discovery experiment.
//! Explicit signed floor for a positive divisor, including negative numerators.
fn bucket(z: i32, q: i32, width: i32) -> i32 {
    let numerator = if q < 0 { -z } else { z };
    numerator.div_euclid(q.abs() * width)
}

#[cfg(kani)]
#[kani::proof]
fn signed_classification_and_bucket_sum() {
    let positive: bool = kani::any();
    let q1 = if positive { 1 } else { -1 };
    let q2 = if positive { 2 } else { -2 };
    let z1 = i32::from(kani::any::<i8>());
    let z2 = i32::from(kani::any::<i8>());
    let y = i32::from(kani::any::<i8>());
    let slot = bucket(z1, q1, 4);
    kani::assume(slot == bucket(z2, q2, 4));
    let left = slot * 4;
    let right = left + 4;
    let a = q1 * y - z1;
    let b = q2 * y - z2;
    let sum = (q1 + q2) * y - (z1 + z2);
    assert_eq!(sum, a + b);
    if (positive && y >= right) || (!positive && y <= left) {
        assert!(a >= 0 && b >= 0 && sum == a.max(0) + b.max(0));
    }
    if (positive && y <= left) || (!positive && y >= right) {
        assert!(a <= 0 && b <= 0 && -sum == (-a).max(0) + (-b).max(0));
    }
    kani::cover!(left < 0 && !positive && y == left && a > 0);
    kani::cover!(positive && a < 0 && b > 0 && sum == 0);
    kani::cover!(left < y && y < right && !positive && a > 0 && b < 0);
}

#[cfg(kani)]
#[kani::proof]
fn isolated_collectible_identity() {
    let magnitude = if kani::any::<bool>() { 1 } else { 2 };
    let lots = if kani::any::<bool>() {
        0
    } else if kani::any::<bool>() {
        magnitude
    } else {
        -magnitude
    };
    let price = i32::from(kani::any::<u8>());
    let index = i32::from(kani::any::<i8>());
    let basis = i32::from(kani::any::<i8>());
    let trading = i32::from(kani::any::<i8>());
    let funding = i32::from(kani::any::<i8>());
    let checkpoint = i32::from(kani::any::<i8>());
    let cash = i32::from(kani::any::<u8>());
    let z = basis - trading - funding - checkpoint;
    let t = lots * price - basis + trading + funding + checkpoint - lots * index;
    assert_eq!(t, lots * (price - index) - z);
    let loss = (-t).max(0);
    let deficit = (-(lots * (price - index) - (z - cash))).max(0);
    assert_eq!(loss.min(cash), loss - deficit);
    kani::cover!(lots < 0 && cash > 0 && deficit > 0);
    kani::cover!(lots == 0 && loss > 0 && deficit == 0);
}
