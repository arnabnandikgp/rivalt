//! Each authenticated row contributes to its owner's cumulative face. A scope
//! with committed capital needs separate release accounting before using an award.
use std::convert::TryFrom;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Totals {
    pub assigned: u64,
    pub residual_numerators: u128,
}

impl Totals {
    /// The caller binds old_face to the canonical owner's accumulator in this run.
    /// Replace that owner's old remainder, including when fractions cross a unit.
    pub fn visit(self, gross: u64, reserve: u64, old_face: u64, face: u64) -> Option<Self> {
        let next_face = old_face.checked_add(face)?;
        if gross == 0 || reserve > gross || next_face > gross {
            return None;
        }
        let denominator = u128::from(gross);
        let prior = u128::from(old_face) * u128::from(reserve);
        let next = u128::from(next_face) * u128::from(reserve);
        let increment = u64::try_from(next / denominator - prior / denominator).ok()?;
        let assigned = self.assigned.checked_add(increment)?;
        if assigned > reserve {
            return None;
        }
        Some(Self {
            assigned,
            residual_numerators: self
                .residual_numerators
                .checked_sub(prior % denominator)?
                .checked_add(next % denominator)?,
        })
    }

    /// Dust comes independently from the owners' fractional numerators.
    /// Backing is an equality check, never an input used to manufacture dust.
    pub fn dust(self, gross: u64, reserve: u64) -> Option<u64> {
        let denominator = u128::from(gross);
        if gross == 0 || reserve > gross || self.residual_numerators % denominator != 0 {
            return None;
        }
        let dust = u64::try_from(self.residual_numerators / denominator).ok()?;
        (self.assigned.checked_add(dust)? == reserve).then_some(dust)
    }
}
