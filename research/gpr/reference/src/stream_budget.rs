//! Independent eager oracle versus the bounded two-pass budget arithmetic.
//! The mathematical oracle sums exact rational entitlements by owner.
// The shared implementation also builds with the pinned SBF toolchain.
#[allow(clippy::manual_is_multiple_of)]
#[path = "../../../../programs/clearing/src/execution/gpr_totals.rs"]
mod candidate;

#[cfg(test)]
mod tests {
    use super::candidate::Totals;
    use crate::{Amount, Book, Leg, Market, Precision, Snapshot, Step};
    use num_traits::{ToPrimitive, Zero};
    use std::collections::{BTreeMap, BTreeSet};

    fn units(n: u64) -> Amount {
        Amount::from_integer(n.into())
    }

    fn compare(rows: &[(usize, u64)], reserve: u64) {
        let gross: u64 = rows.iter().map(|row| row.1).sum();
        let name = |id| format!("owner-{id}");
        let mut faces = BTreeMap::new();
        let mut totals = Totals::default();
        for &(id, face) in rows {
            let prior = faces.entry(name(id)).or_insert(0u64);
            totals = totals.visit(gross, reserve, *prior, face).unwrap();
            *prior += face;
        }
        let dust = totals.dust(gross, reserve).unwrap();
        let flat = |claim| Leg {
            lots: 0,
            realized: claim,
            open: Amount::zero(),
            funding: Amount::zero(),
            isolated: true,
        };
        // Independently construct a fully reconciled default from the original
        // rows. Three-law audit runs on construction and every reference step.
        let mut legs = BTreeMap::new();
        for &(id, face) in rows {
            legs.entry(name(id))
                .or_insert_with(|| flat(units(0)))
                .realized += units(face);
        }
        legs.insert("debtor".into(), flat(units(reserve) - units(gross)));
        let cash = legs.keys().map(|owner| (owner.clone(), units(0))).collect();
        let market = Market {
            mark: units(100),
            funding_index: units(0),
            maintenance_bps: 500,
            available: units(reserve),
            legs,
            verified_debtors: BTreeSet::from(["debtor".into()]),
            prior_adjustments: vec![],
        };
        let mut book = Book::with_precision(
            Snapshot {
                vault: units(reserve),
                surplus: units(0),
                cash,
                markets: BTreeMap::from([(1, market)]),
            },
            1,
            Precision::InternalUnit(units(1)),
        )
        .unwrap();
        book.apply(Step::WriteOff("debtor")).unwrap();
        book.apply(Step::Seal).unwrap();
        assert_eq!(book.market_dust(), &units(dust));
        assert_eq!(book.terms().unwrap().remaining, units(totals.assigned));
        for (owner, face) in faces.iter().rev().filter(|(_, f)| **f > 0) {
            let eager = book.historical(owner);
            let paid = units(*face) * units(reserve) / units(gross);
            assert_eq!(eager, paid.floor());
            book.apply(Step::Redeem {
                owner,
                signer: owner,
                face: units(*face),
            })
            .unwrap();
            assert_eq!(book.cash(owner), Some(&eager));
        }
        assert!(book.terms().unwrap().remaining.is_zero());
        assert_eq!(book.market_dust().to_integer().to_u64(), Some(dust));
    }

    #[test]
    fn repeated_owners_zero_budget_and_visit_order_match_rational_ledger() {
        for a in 1..=3 {
            for b in 1..=3 {
                for c in 1..=3 {
                    for reserve in 0..a + b + c {
                        // Alice's two nonadjacent fragments often cross a whole unit.
                        compare(&[(0, a), (1, b), (0, c), (2, 0)], reserve);
                        compare(&[(0, c), (0, a), (2, 0), (1, b)], reserve);
                        compare(&[(0, a), (1, b), (2, c)], reserve);
                    }
                }
            }
        }
    }

    #[test]
    fn full_width_and_corrupt_or_incomplete_accumulators() {
        let gross = u64::MAX;
        for reserve in [0, 1, gross / 2, gross - 1] {
            let first = Totals::default()
                .visit(gross, reserve, 0, gross - 1)
                .unwrap();
            let last = first.visit(gross, reserve, gross - 1, 1).unwrap();
            assert_eq!(last.assigned, reserve);
            assert_eq!(last.dust(gross, reserve), Some(0));
        }
        assert!(Totals::default().visit(gross, 2, gross, 1).is_none());
        assert!(Totals::default().visit(10, 3, 1, 2).is_none());
        assert!(Totals::default().visit(0, 0, 0, 0).is_none());
        assert!(Totals::default().dust(5, 3).is_none());
        assert!(Totals {
            assigned: 2,
            residual_numerators: 3
        }
        .dust(5, 3)
        .is_none());
    }

    #[test]
    fn one_hundred_thousand_fragmented_sources() {
        // 100,000 flat source rows in two visits per owner. Their combined
        // rights cross an integer even though each individual source earns < 1.
        let mut totals = Totals::default();
        for old in [0, 1] {
            for _ in 0..50_000 {
                totals = totals.visit(100_000, 75_000, old, 1).unwrap();
            }
        }
        assert_eq!(totals.assigned, 50_000);
        assert_eq!(totals.dust(100_000, 75_000), Some(25_000));
    }
}

#[cfg(kani)]
#[kani::proof]
fn streamed_owner_residues() {
    let first = u64::from(kani::any::<u8>() & 7);
    let middle = u64::from(kani::any::<u8>() & 7);
    kani::assume(first + middle <= 10);
    let last = 10 - first - middle;
    let a = candidate::Totals::default().visit(10, 7, 0, first).unwrap();
    let b = a.visit(10, 7, 0, middle).unwrap();
    let c = b.visit(10, 7, first, last).unwrap();
    let shares = (first + last) * 7 / 10 + middle * 7 / 10;
    let residues = (first + last) * 7 % 10 + middle * 7 % 10;
    assert_eq!(c.assigned, shares);
    assert_eq!(c.dust(10, 7), Some(residues / 10));
    assert_eq!(shares + residues / 10, 7);
    kani::cover!(first > 0 && last > 0 && (first + last) * 7 / 10 > first * 7 / 10 + last * 7 / 10);
    kani::cover!(residues == 10);
    kani::cover!(residues == 0 && first > 0 && last > 0);
}
