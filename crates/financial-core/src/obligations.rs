//! Mark-independent accounting for a conservative, flat-market recovery.
//!
//! The adapter owns membership. Start from an empty market and replace the old
//! canonical contribution alongside every financial mutation. Never initialize
//! a shard from a keeper-supplied total. These values do not authorize release.
pub mod live;
pub mod payment;
pub mod scan;

use crate::{bounded, Error, Position, Result, MAX_CASH, SCALE};

/// Same power-of-two range as the clearing risk layout.
pub const MAX_SHARDS: u16 = 32;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SlotState {
    pub position: Position,
    pub funded_fraction: i128,
    pub reserved_atoms: i128,
    pub orders: u32,
    pub cross: bool,
}

/// A single financial slot or one outstanding generation receipt.
/// Receipt accounting blocks reconciliation until settlement finishes. Its
/// reserved assets cannot increase the amount available for ordinary payment.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Contribution(Totals);

impl Contribution {
    pub const EMPTY: Self = Self(Totals::ZERO);
    pub const RECEIPT: Self = Self(Totals {
        receipts: 1,
        ..Totals::ZERO
    });

    pub fn slot(state: SlotState) -> Result<Self> {
        let p = state.position.validate()?;
        bounded(state.funded_fraction, 0, SCALE - 1)?;
        bounded(state.reserved_atoms, 0, MAX_CASH)?;
        // Open value depends on the mark and funding. Never net one open side
        // against another or count marked profit as a payment entitlement.
        let flat = if p.q == 0 {
            p.trading.checked_add(p.funding).ok_or(Error::Arithmetic)?
        } else {
            0
        };
        let encumbered = state.orders != 0 || state.reserved_atoms != 0;
        let fractional = state.funded_fraction != 0 || flat % SCALE != 0;
        let live = p.q != 0 || flat != 0 || encumbered || fractional;
        Ok(Self(Totals {
            open: u64::from(p.q != 0),
            encumbered: u64::from(encumbered),
            cross: u64::from(state.cross && live),
            fractional: u64::from(fractional),
            receipts: 0,
            credit_units: flat.max(0) as u128,
            debt_units: flat.min(0).unsigned_abs(),
        }))
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Totals {
    pub open: u64,
    pub encumbered: u64,
    pub cross: u64,
    pub fractional: u64,
    pub receipts: u64,
    pub credit_units: u128,
    pub debt_units: u128,
}

impl Totals {
    const ZERO: Self = Self {
        open: 0,
        encumbered: 0,
        cross: 0,
        fractional: 0,
        receipts: 0,
        credit_units: 0,
        debt_units: 0,
    };

    /// This is only the holder side of the equality. The caller must independently
    /// check the pool, insurance journal, custody, holds and risk qualifications.
    pub fn flat_credit(self) -> Option<u128> {
        (self
            == Self {
                credit_units: self.credit_units,
                ..Self::ZERO
            })
        .then_some(self.credit_units)
    }

    fn replace(self, old: Self, new: Self) -> Result<Self> {
        macro_rules! change {
            ($field:ident) => {
                self.$field
                    .checked_sub(old.$field)
                    .and_then(|v| v.checked_add(new.$field))
                    .ok_or(Error::Arithmetic)?
            };
        }
        Ok(Self {
            open: change!(open),
            encumbered: change!(encumbered),
            cross: change!(cross),
            fractional: change!(fractional),
            receipts: change!(receipts),
            credit_units: change!(credit_units),
            debt_units: change!(debt_units),
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Layout {
    pub market: u32,
    pub shards: u16,
}

impl Layout {
    fn validate(self) -> Result<()> {
        if self.shards.is_power_of_two() && self.shards <= MAX_SHARDS {
            Ok(())
        } else {
            Err(Error::Bounds)
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Shard {
    layout: Layout,
    index: u16,
    sequence: u64,
    totals: Totals,
}

impl Shard {
    pub fn empty(layout: Layout, index: u16) -> Result<Self> {
        layout.validate()?;
        if index >= layout.shards {
            return Err(Error::Bounds);
        }
        Ok(Self {
            layout,
            index,
            sequence: 0,
            totals: Totals::ZERO,
        })
    }

    pub fn sequence(&self) -> u64 {
        self.sequence
    }

    /// Authenticate both sides against the same slot (or receipt) at the
    /// adapter boundary. This sequence alone cannot establish member identity.
    pub fn replace(self, expected: u64, old: Contribution, new: Contribution) -> Result<Self> {
        if self.sequence != expected {
            return Err(Error::Restricted);
        }
        let totals = self.totals.replace(old.0, new.0)?;
        if totals == self.totals {
            return Ok(self);
        }
        Ok(Self {
            sequence: expected.checked_add(1).ok_or(Error::Arithmetic)?,
            totals,
            ..self
        })
    }
}

/// Read all configured shards in canonical order in one observation. Requiring
/// each exact ordinal rules out omitted or repeated shards without a bitmap.
pub fn observe(layout: Layout, shards: &[Shard]) -> Result<Totals> {
    layout.validate()?;
    if shards.len() != usize::from(layout.shards) {
        return Err(Error::IncompletePortfolio);
    }
    let mut result = Totals::ZERO;
    for (i, shard) in shards.iter().enumerate() {
        if shard.layout != layout || usize::from(shard.index) != i {
            return Err(Error::IncompletePortfolio);
        }
        result = result.replace(Totals::ZERO, shard.totals)?;
    }
    Ok(result)
}
#[cfg(kani)]
#[kani::proof]
fn recovery_disjoint_claims_survive_replacement() {
    // Verify the replacement arithmetic separately from slot classification.
    // Symbolic magnitudes are in internal units. The fractional flag is
    // intentionally absent here. Neither cohort eligibility nor rounding is inferred.
    let peer = u128::from(kani::any::<u16>());
    let old = i128::from(kani::any::<i16>());
    let new = i128::from(kani::any::<i16>());
    let slot = |amount: i128| {
        Contribution(Totals {
            credit_units: amount.max(0) as u128,
            debt_units: amount.min(0).unsigned_abs(),
            ..Totals::ZERO
        })
    };
    let layout = Layout {
        market: 1,
        shards: 1,
    };
    let empty = Contribution::EMPTY;
    let first = Shard::empty(layout, 0)
        .unwrap()
        .replace(0, empty, slot(peer as i128))
        .unwrap();
    let both = first.replace(first.sequence(), empty, slot(old)).unwrap();
    let next = both.replace(both.sequence(), slot(old), slot(new)).unwrap();
    assert_eq!(next.totals.credit_units, peer + new.max(0) as u128);
    assert_eq!(next.totals.debt_units, new.min(0).unsigned_abs());
    assert_eq!(next.totals.open, 0);
    kani::cover!(old < 0 && new > 0 && peer > 0);
}

#[cfg(kani)]
#[kani::proof]
fn recovery_sequence_never_wraps() {
    let mut shard = Shard::empty(
        Layout {
            market: 2,
            shards: 1,
        },
        0,
    )
    .unwrap();
    shard.sequence = kani::any();
    let expected: u64 = kani::any();
    let result = shard.replace(expected, Contribution::EMPTY, Contribution::RECEIPT);
    assert_eq!(
        result.is_ok(),
        expected == shard.sequence && expected < u64::MAX
    );
    if let Ok(after) = result {
        assert_eq!(after.sequence, expected + 1);
        assert_eq!(after.totals.flat_credit(), None);
    }
    kani::cover!(expected == shard.sequence && expected == u64::MAX);
}
#[cfg(kani)]
#[kani::proof]
fn recovery_whole_atom_boundary() {
    // The signed amounts are in internal units around +1 and -1 whole atom.
    let gap = i128::from(kani::any::<i16>());
    let negative = kani::any::<bool>();
    let amount = if negative { -SCALE } else { SCALE };
    let slot = Contribution::slot(SlotState {
        position: Position {
            trading: amount,
            funding: gap,
            ..Position::default()
        },
        ..SlotState::default()
    })
    .unwrap()
    .0;
    assert_eq!(slot.fractional == 0, gap == 0);
    assert_eq!(slot.flat_credit().is_some(), !negative && gap == 0);
    assert_eq!(
        slot.credit_units as i128 - slot.debt_units as i128,
        amount + gap
    );
    kani::cover!(!negative && gap == 0);
    kani::cover!(negative && gap == 1);
}
