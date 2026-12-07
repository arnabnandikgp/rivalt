//! Movement is denominated in the original checkpoint's escrow numerator.
pub fn transfer(from: u128, to: u128, amount: u128) -> Option<(u128, u128)> {
    if amount == 0 {
        return None;
    }
    Some((from.checked_sub(amount)?, to.checked_add(amount)?))
}

#[cfg(kani)]
#[kani::proof]
fn authorized_assignment_preserves_every_unit() {
    let from: u128 = kani::any();
    let to: u128 = kani::any();
    let n: u128 = kani::any();
    kani::assume(from.checked_add(to).is_some());
    match transfer(from, to, n) {
        Some((a, b)) => {
            assert!(n > 0 && n <= from);
            assert_eq!(a + b, from + to);
            assert_eq!(from - a, b - to);
            kani::cover!(a > 0 && b > to);
            kani::cover!(a == 0 && from > 0);
        }
        None => {
            assert!(n == 0 || n > from);
            kani::cover!(n > from);
        }
    }
}
