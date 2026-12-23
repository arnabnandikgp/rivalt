//! Local experiment. No public instruction to import financial state.
#[cfg(feature = "bank")]
mod bank;

/// Exact floor(x*s/g), including products that cannot fit u128.
/// Bound the slow path by the number of bits in x. All args fit positive i128,
/// hence each remainder double/add fits u128.
pub fn pro_rata(x: u128, s: u128, g: u128) -> Option<u128> {
    if x > g || s > g || g == 0 || g > i128::MAX as u128 {
        return None;
    }
    if let Some(prod) = x.checked_mul(s) {
        return Some(prod / g);
    }
    let (mut q, mut r) = (0u128, 0u128);
    for k in (0..128 - x.leading_zeros()).rev() {
        q *= 2;
        r *= 2;
        if r >= g {
            r -= g;
            q += 1;
        }
        if x >> k & 1 != 0 {
            r += s;
            if r >= g {
                r -= g;
                q += 1;
            }
        }
    }
    Some(q)
}

/// Scoped session. No non-cohort claims or resources left in this slice.
/// signed = G - D; signed - S + X = 0. Only after full classification.
pub fn denominator(s: i128, d: i128, x: i128, remaining: u64) -> Option<i128> {
    if remaining != 0 || s < 0 || d < 0 {
        return None;
    }
    let g = s.checked_add(d)?.checked_sub(x)?;
    (g > 0 && g >= s).then_some(g)
}

#[cfg(kani)]
mod proofs {
    use super::*;
    #[kani::proof]
    fn complete() {
        let pos: u16 = kani::any();
        let debt: u16 = kani::any();
        let draw: u16 = kani::any();
        let remaining: u16 = kani::any();
        kani::assume(pos > 0 && debt <= pos && draw <= debt);
        let pool = pos - debt + draw;
        let out = denominator(pool.into(), debt.into(), draw.into(), remaining.into());
        assert_eq!(out, (remaining == 0).then_some(i128::from(pos)));
        kani::cover!(out.is_some() && draw > 0 && debt > draw);
        kani::cover!(out.is_none() && draw == 0);
    }
    #[kani::proof]
    #[kani::unwind(1)]
    fn split() {
        let a: u8 = kani::any();
        let b: u8 = kani::any();
        kani::assume(a > 0 && b > 0 && a <= 15 && b <= 15);
        let (a, b) = (u128::from(a), u128::from(b));
        let g = 31;
        let s = 17;
        let left = pro_rata(a, s, g).unwrap();
        let right = pro_rata(b, s, g).unwrap();
        let whole = pro_rata(a + b, s, g).unwrap();
        let extra = whole - left - right;
        assert!(extra <= 1 && whole <= s);
        kani::cover!(extra == 1);
        kani::cover!(extra == 0);
    }
}

#[cfg(kani)]
mod coverage {
    // Small signed stripe deltas. One source changes class on a different
    // stripe from the one that recorded its previous membership.
    #[kani::proof]
    fn stripe_completeness() {
        let a: i8 = kani::any();
        let b: i8 = kani::any();
        let c: i8 = kani::any();
        let initial = i16::from(a) + i16::from(b) + i16::from(c);
        let from = i16::from(kani::any::<bool>());
        let to = i16::from(kani::any::<bool>());
        kani::assume(initial >= from);
        let next = i16::from(a) + to - from;
        let consumed = i16::from(kani::any::<u8>());
        let actual = initial - from + to;
        kani::assume(consumed <= actual);
        let sum = next + i16::from(b) - consumed + i16::from(c);
        assert_eq!(sum == 0, consumed == actual);
        kani::cover!(sum == 0 && next < 0 && consumed > 0);
        kani::cover!(sum > 0 && from != to);
    }
    // rho=2/3. X, Y, W, cash in integer units. Check the direction of
    // the endpoint bound on BOTH sides, including a nonzero rounding loss.
    #[kani::proof]
    fn tick_envelope() {
        let long: bool = kani::any();
        let q = if long { 1i32 } else { -1 };
        let x = i32::from(kani::any::<i8>());
        let y = i32::from(kani::any::<i8>());
        let w = i32::from(kani::any::<i8>());
        let c = i32::from(kani::any::<u8>());
        kani::assume(
            (-8..8).contains(&x) && (-8..8).contains(&y) && (-8..8).contains(&w) && c < 16,
        );
        let f = q * y - w - c;
        kani::assume(f >= 0);
        let low = i32::from(kani::any::<i8>());
        kani::assume(low <= q * w && q * w < low + 4);
        let edge = if long { low + 4 } else { low };
        // Euclidean quotient characterized by its unique remainder.
        let award = i32::from(kani::any::<u8>());
        let remainder = 2 * f - 3 * award;
        kani::assume((0..3).contains(&remainder));
        let exact = q * (x - y) + c + award;
        let bound = q * (3 * x - y - 2 * edge) - 3;
        assert!(bound <= 3 * exact);
        assert!(exact > 0 || bound <= 0);
        kani::cover!(long && exact <= 0 && q * x > w && remainder != 0);
        kani::cover!(!long && exact <= 0 && q * x > w && remainder != 0);
        kani::cover!(bound > 0);
    }
}
