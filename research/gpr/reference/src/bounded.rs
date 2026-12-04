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
