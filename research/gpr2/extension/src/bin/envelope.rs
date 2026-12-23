//! Bounded-storage comparator. Output a range, never certify an uncertain floor.
//! Maintain the outstanding face using 28 *additional* decimal digits on both
//! sides. Multiplication by a lot count (at most 10^8) always fits u128 after
//! splitting whole units, even on a non-terminating decimal expansion.
use rivalt_gpr2_lab::pro_rata;
use std::io::{self, BufRead};
const B: u128 = 10u128.pow(28);
const MAX: u128 = 100_000_000;
#[derive(Clone, Copy)]
struct Fixed {
    units: u128,
    tail: u128,
}
impl Fixed {
    fn retained(self, new: u128, old: u128, up: bool) -> Self {
        assert!(new < old && old <= MAX);
        let head = self.units / old * new;
        let rest = (self.units % old) * new;
        let numer = (rest % old) * B + self.tail * new;
        let frac = if up { numer.div_ceil(old) } else { numer / old };
        Self {
            units: head + rest / old + frac / B,
            tail: frac % B,
        }
    }
    fn earned(self, total: u128, r: u128, g: u128) -> u128 {
        // floor(((total-units) - tail/B)*r/g). Compare exact remainders
        // without multiplying two full-width integers.
        let x = total - self.units;
        let due = pro_rata(x, r, g).unwrap();
        if self.tail == 0 || r == 0 {
            return due;
        }
        let rem = mulmod(x, r, g);
        if rem >= r {
            return due;
        }
        let threshold = (B / r) * rem + pro_rata(B % r, rem, r).unwrap();
        due - u128::from(threshold < self.tail)
    }
}
fn mulmod(a: u128, b: u128, m: u128) -> u128 {
    if let Some(v) = a.checked_mul(b) {
        return v % m;
    }
    assert!(m <= i128::MAX as u128 && a <= m && b <= m);
    let mut r = 0;
    for j in (0..128).rev() {
        r = (r + r) % m;
        if a >> j & 1 == 1 {
            r = (r + b) % m;
        }
    }
    r
}
fn main() {
    for line in io::stdin().lock().lines() {
        let v: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        let (open, total, r, g) = (
            v[0] as u128,
            (v[0] + v[1]) as u128,
            v[2] as u128,
            v[3] as u128,
        );
        let mut low = Fixed {
            units: open,
            tail: 0,
        };
        let mut high = low;
        let mut q = v[4];
        for &after in &v[5..] {
            if q == 0 || after == q {
                print!(" x");
                continue;
            }
            let old = q.unsigned_abs();
            assert!(old <= MAX && after.unsigned_abs() <= MAX);
            let retained = if after.signum() == q.signum() {
                after.unsigned_abs()
            } else {
                0
            };
            if retained < old {
                high = high.retained(retained, old, true);
                low = low.retained(retained, old, false);
            }
            let a = high.earned(total, r, g);
            let b = low.earned(total, r, g);
            assert!(a <= b && b - a <= 1);
            print!(" {a}:{b}");
            q = if retained == 0 { 0 } else { after };
        }
        println!();
    }
}
