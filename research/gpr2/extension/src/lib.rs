//! Research extension. One owner with one historical open right and optional
//! released face. All other owners have separate records. No SPL authority here.
use rivalt_gpr2_lab::pro_rata;

#[cfg(feature = "bank")]
mod bank;

fn gcd(mut a: u128, mut b: u128) -> u128 {
    while b != 0 {
        (a, b) = (b, a % b);
    }
    a
}

/// Outstanding fraction of original locked face per current lot = n/d.
/// Pure reductions change only q. Same-side adds dilute n/d without releasing
/// anything. The backing ratio stays outside this struct and never moves.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[cfg_attr(
    feature = "bank",
    derive(borsh::BorshDeserialize, borsh::BorshSerialize)
)]
pub struct Right {
    q: i128,
    n: u128,
    d: u128,
    credited: u128,
}

#[derive(Clone, Copy)]
pub struct Terms {
    pub open: u128,
    pub free: u128,
    pub reserve: u128,
    pub gross: u128,
}

impl Terms {
    fn full(self) -> Option<u128> {
        pro_rata(self.open.checked_add(self.free)?, self.reserve, self.gross)
    }
    // Strictly positive historical remainder until a flat or reversal.
    // For this one-source owner the maximum possible pre-close cumulative
    // award is ceil(full exact entitlement) - 1, including at a new addition.
    fn ceiling(self) -> Option<u128> {
        let full = self.full()?;
        let integral =
            (self.open + self.free).is_multiple_of(self.gross / gcd(self.reserve, self.gross));
        Some(full.saturating_sub(u128::from(integral)))
    }
    pub fn begin(self, q: i128) -> Option<Right> {
        self.full()?;
        if q == 0 || self.open == 0 {
            return None;
        }
        let d = q.unsigned_abs();
        let credited = pro_rata(self.free, self.reserve, self.gross)?;
        Right {
            q,
            n: 1,
            d,
            credited,
        }
        .normalize(self)
    }
}
impl Right {
    pub fn credit(self) -> u128 {
        self.credited
    }
    pub fn lots(self) -> i128 {
        self.q
    }
    fn normalize(mut self, t: Terms) -> Option<Self> {
        if self.credited == t.ceiling()? {
            // No positive residual fraction can change any future pre-close
            // floor. This terminal state is valid only for one sealed scope.
            self.n = 0;
            self.d = 1;
        }
        if t.gross.checked_mul(self.d)? > i128::MAX as u128 {
            return None;
        }
        Some(self)
    }
    pub fn advance(self, t: Terms, after: i128) -> Option<Self> {
        if self.q == 0 || after == self.q {
            return None;
        }
        let full = t.full()?;
        if self.q.signum() != after.signum() {
            // Historical side retired. Fresh reverse inventory has no rights.
            return Some(Self {
                q: 0,
                n: 0,
                d: 1,
                credited: full,
            });
        }
        let mut next = Self { q: after, ..self };
        if self.n == 0 {
            return Some(next);
        }
        let old = self.q.unsigned_abs();
        let size = after.unsigned_abs();
        if size > old {
            let held = self.n.checked_mul(old)?;
            let cancel = gcd(held, self.d);
            let (a, b) = (held / cancel, self.d / cancel);
            let lots_cancel = gcd(a, size);
            next.n = a / lots_cancel;
            next.d = b.checked_mul(size / lots_cancel)?;
            // Preflight the entire remaining run of reductions on this add.
            return next.normalize(t);
        }
        let released = self.d.checked_sub(self.n.checked_mul(size)?)?;
        let scaled = t
            .free
            .checked_mul(self.d)?
            .checked_add(t.open.checked_mul(released)?)?;
        next.credited = pro_rata(scaled, t.reserve, t.gross.checked_mul(self.d)?)?;
        if next.credited < self.credited || next.credited > full {
            return None;
        }
        next.normalize(t)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn alternating_halves_saturate_and_full_close_still_releases_the_last_unit() {
        let t = Terms {
            open: 20,
            free: 0,
            reserve: 10,
            gross: 20,
        };
        let mut r = t.begin(2).unwrap();
        for _ in 0..512 {
            r = r.advance(t, 1).unwrap().advance(t, 2).unwrap();
        }
        assert_eq!(r.credit(), 9);
        assert_eq!(r.advance(t, -1).unwrap().credit(), 10);
    }

    #[test]
    fn pathological_new_add_can_fail_but_never_strands_a_reduction() {
        let t = Terms {
            open: 1_000_000,
            free: 0,
            reserve: 999_999,
            gross: 1_000_000,
        };
        let mut r = t.begin(1000).unwrap();
        for _ in 0..128 {
            let after = r.advance(t, 999).unwrap();
            if let Some(next) = after.advance(t, 1000) {
                r = next;
            } else {
                for n in 0..999 {
                    let partial = after.advance(t, n).unwrap();
                    assert!(partial.credit() >= after.credit());
                    if n > 0 {
                        assert_eq!(partial.advance(t, 0).unwrap().credit(), 999_999);
                    }
                }
                return;
            }
        }
        panic!("expected exact ratio growth to exceed this representation");
    }
}

#[cfg(kani)]
mod proofs {
    use rivalt_v03_core::resolution::{DrawBudget, InsuranceBalances};
    #[kani::proof]
    fn no_extra_capacity_from_surplus_or_refund() {
        let fund = i128::from(kani::any::<u8>());
        let limit = i128::from(kani::any::<u8>());
        let spent = i128::from(kani::any::<u8>());
        let next = kani::any::<bool>();
        kani::assume(spent <= limit);
        let state = InsuranceBalances {
            market: 1,
            custody_shard: 0,
            insurance_tokens: fund + i128::from(kani::any::<u8>()),
            insurance_funded: fund,
            custody_tokens: 2,
            available_units: 0,
            refund_units: i128::from(kani::any::<u8>()),
            budget: DrawBudget {
                funding_epoch: 2,
                limit_atoms: limit,
                drawn_atoms: spent,
            },
        };
        let n = state.drawable_atoms(2 + u64::from(next)).unwrap();
        let used = if next { 0 } else { spent };
        assert!(n >= 0 && n <= fund && used + n <= limit);
        assert!(n == fund || n + used == limit);
        assert!(state.drawable_atoms(1).is_err());
        kani::cover!(!next && spent > 0 && n > 0 && n < fund);
        kani::cover!(next && spent == limit && n > 0);
        kani::cover!(fund == 0 && state.insurance_tokens > 0 && n == 0);
    }
}
