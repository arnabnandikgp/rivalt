//! Small pure functions shared by the generated adapter and bounded proofs.
pub fn delta(before: bool, after: bool) -> i64 {
    i64::from(after) - i64::from(before)
}

pub fn gcd(mut a: i128, mut b: i128) -> i128 {
    while b != 0 {
        (a, b) = (b, a % b);
    }
    a
}

/// Reject a non-integral award. Division before multiplication limits overflow.
pub fn exact(face: i128, award: i128, part: i128) -> Option<i128> {
    if !(0 < award && award <= face && 0 < part && part <= face) {
        return None;
    }
    let g = gcd(face, award);
    let d = face / g;
    if part % d != 0 {
        return None;
    }
    (part / d).checked_mul(award / g)
}

#[cfg(kani)]
mod proofs {
    use super::*;
    #[kani::proof]
    fn stripe_conservation() {
        let mut stripe = [0i64; 4];
        let mut sources = [false; 3];
        // Entries, exits, repeated touches and opposite deltas through any stripe.
        for _ in 0..5 {
            let src = usize::from(kani::any::<u8>() % 3);
            let fee = usize::from(kani::any::<u8>() % 4);
            let next: bool = kani::any();
            stripe[fee] += delta(sources[src], next);
            sources[src] = next;
            let sum = stripe[0] + stripe[1] + stripe[2] + stripe[3];
            assert_eq!(
                sum,
                sources[0] as i64 + sources[1] as i64 + sources[2] as i64
            );
            kani::cover!(sum == 2 && stripe[0] < 0);
        }
    }

    #[kani::proof]
    #[kani::unwind(10)]
    fn exact_split() {
        let a = i128::from(kani::any::<u8>() % 12 + 1);
        let b = i128::from(kani::any::<u8>() % 12 + 1);
        let r = i128::from(kani::any::<u8>() % 24 + 1);
        let g = a + b;
        kani::assume(r < g);
        let x = exact(g, r, a);
        let y = exact(g, r, b);
        if let (Some(x), Some(y)) = (x, y) {
            assert!(x * g == r * a && y * g == r * b && x + y == r);
            kani::cover!(x != y && x > 1);
        } else {
            assert!(a * r % g != 0 && b * r % g != 0);
            kani::cover!(r == 1);
        }
    }
}
