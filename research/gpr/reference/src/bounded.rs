//! Checked finite-width comparison for exact entitlement. A nonzero remainder
//! is part of the entitlement. No dust transfer or rounding policy lives here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Terms {
    pub reserve: u128,
    pub gross: u128,
}

impl Terms {
    pub fn new(available: u128, gross: u128) -> Self {
        Self {
            reserve: available.min(gross),
            gross,
        }
    }

    /// (whole accounting units, numerator of the fraction with denominator gross).
    /// An empty book has exactly zero entitlement. Wider products fail closed.
    pub fn entitlement(self, consumed_face: u128) -> Option<(u128, u128)> {
        if consumed_face > self.gross || self.reserve > self.gross {
            return None;
        }
        if self.gross == 0 {
            return Some((0, 0));
        }
        let product = consumed_face.checked_mul(self.reserve)?;
        Some((product / self.gross, product % self.gross))
    }
}

#[cfg(kani)]
#[kani::proof]
fn bounded_entitlement() {
    let gross = u128::from(kani::any::<u8>());
    let available = u128::from(kani::any::<u8>());
    let face = u128::from(kani::any::<u8>());
    kani::assume(gross <= 15 && available <= 15 && face <= gross);
    let t = Terms::new(available, gross);
    let (units, rem) = t.entitlement(face).unwrap();
    assert!(units <= t.reserve && units <= face);
    assert!(rem < gross || (gross == 0 && rem == 0));
    assert_eq!(units * gross + rem, face * t.reserve);
    kani::cover!(gross == 0);
    kani::cover!(gross == 3 && available == 1 && face == 1 && rem == 1);
    kani::cover!(gross > 0 && available > gross && units == face);
}

#[cfg(kani)]
#[kani::proof]
fn cumulative_debits() {
    let gross = u128::from(kani::any::<u8>());
    let available = u128::from(kani::any::<u8>());
    let first = u128::from(kani::any::<u8>());
    let second = u128::from(kani::any::<u8>());
    kani::assume(gross > 0 && gross <= 15 && available <= 15 && first + second <= gross);
    let t = Terms::new(available, gross);
    let (a, _) = t.entitlement(first).unwrap();
    let (b, _) = t.entitlement(first + second).unwrap();
    let (all, rem) = t.entitlement(gross).unwrap();
    assert!(a <= b && b <= all && rem == 0 && all == t.reserve);
    assert_eq!(a + (b - a) + (all - b), all);
    assert!(t.entitlement(gross + 1).is_none());
    kani::cover!(a > 0 && b > a && all > b);
}

/// Indivisible units earned only by combining two differently locked scopes.
/// The inputs are faces before the common proportional impairment.
pub fn two_scope_budget(terms: Terms, first: u128, second: u128) -> Option<(u128, u128, u128)> {
    let (owner, _) = terms.entitlement(first.checked_add(second)?)?;
    let (a, _) = terms.entitlement(first)?;
    let (b, _) = terms.entitlement(second)?;
    Some((a, b, owner.checked_sub(a)?.checked_sub(b)?))
}

#[cfg(kani)]
#[kani::proof]
fn bounded_joint_ownership() {
    let gross = u128::from(kani::any::<u8>());
    let available = u128::from(kani::any::<u8>());
    let a = u128::from(kani::any::<u8>());
    let b = u128::from(kani::any::<u8>());
    kani::assume(gross > 0 && gross <= 15 && available <= 15 && a + b <= gross);
    let terms = Terms::new(available, gross);
    let (x, y, joint) = two_scope_budget(terms, a, b).unwrap();
    let (owner, _) = terms.entitlement(a + b).unwrap();
    assert!(joint <= 1 && owner == x + y + joint);
    assert!(x <= a && y <= b && owner <= terms.reserve);
    kani::cover!(
        gross == 5 && available == 3 && a == 1 && b == 1 && x == 0 && y == 0 && joint == 1
    );
    kani::cover!(x > 0 && y > 0 && joint == 0);
}

/// Three fractional contributions with a common denominator, in owner-selected order.
/// Consume only cleared, unspent numerators. This bounded comparison uses exact integers.
pub fn release_three(gross: u16, remaining: &mut [u16; 3], cleared: [bool; 3]) -> Option<u16> {
    if gross == 0 || remaining.iter().any(|&n| n >= gross) {
        return None;
    }
    let available: u32 = remaining
        .iter()
        .zip(cleared)
        .filter(|(_, eligible)| *eligible)
        .map(|(&n, _)| u32::from(n))
        .sum();
    let paid = available / u32::from(gross);
    let mut debit = paid * u32::from(gross);
    for (amount, eligible) in remaining.iter_mut().zip(cleared) {
        if eligible {
            let used = debit.min(u32::from(*amount)) as u16;
            *amount -= used;
            debit -= u32::from(used);
        }
    }
    // The sum of three proper fractions is less than three.
    Some(paid as u16)
}

#[cfg(kani)]
#[kani::proof]
#[kani::unwind(5)]
fn bounded_partial_joint_release() {
    let gross = u16::from(kani::any::<u8>());
    let initial = [kani::any::<u8>(), kani::any::<u8>(), kani::any::<u8>()].map(u16::from);
    kani::assume(gross > 0 && gross <= 15 && initial.iter().all(|n| *n < gross));
    let mut left = initial;
    let first = release_three(gross, &mut left, [true, true, false]).unwrap();
    assert_eq!(left[2], initial[2]);
    assert_eq!(first * gross + left[0] + left[1], initial[0] + initial[1]);
    assert_eq!(
        release_three(gross, &mut left, [true, true, false]),
        Some(0)
    );
    let last = release_three(gross, &mut left, [true, true, true]).unwrap();
    assert_eq!(first + last, initial.iter().sum::<u16>() / gross);
    assert_eq!(
        (first + last) * gross + left.iter().sum::<u16>(),
        initial.iter().sum::<u16>()
    );
    kani::cover!(first == 1 && last == 1);
    kani::cover!(first == 0 && last > 0);
}
