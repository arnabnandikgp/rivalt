//! Exact reassignment within one funded distribution at its original denominator.
pub fn transfer(from: u128, to: u128, amount: u128) -> Option<(u128, u128)> {
    if amount == 0 {
        return None;
    }
    Some((from.checked_sub(amount)?, to.checked_add(amount)?))
}

#[cfg(kani)]
#[kani::proof]
fn investor_assignment_conserves_units() {
    let a: u128 = kani::any();
    let b: u128 = kani::any();
    let n: u128 = kani::any();
    kani::assume(a.checked_add(b).is_some());
    match transfer(a, b, n) {
        Some((left, right)) => {
            assert!(n > 0 && n <= a);
            assert_eq!(left + right, a + b);
            assert_eq!(a - left, right - b);
            kani::cover!(left == 0 && a > 0);
            kani::cover!(left > 0 && right > b);
        }
        None => {
            assert!(n == 0 || n > a);
            kani::cover!(n > a);
        }
    }
}
