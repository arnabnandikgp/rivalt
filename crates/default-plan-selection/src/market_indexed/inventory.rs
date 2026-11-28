//! Certify an independently funded loss market with any number of matched parties.
//! The selector must attain its physical, proportionality and lot-count bounds.
use super::*;
use crate::compact_book::{select, Debtor, Winner};

/// The baseline frame is followed by one complete terminal rate calculation.
pub const INVENTORY_PLAN: u8 = 64;

pub(super) struct Distribution {
    market: usize,
    total: u64,
    member_deltas: Vec<i64>,
    pub(super) matches: Vec<(u16, crate::compact_book::Pair)>,
}

impl Distribution {
    pub(super) fn pairs(&self) -> [Pair<'_>; WIDTH] {
        let mut markets = [Pair::default(); WIDTH];
        markets[self.market] = Pair {
            maximum: self.total,
            distribution: &self.member_deltas,
            ..Pair::default()
        };
        markets
    }
}

pub(super) fn allocate(book: &Book, baseline: &Flow, episode: Episode) -> Result<Distribution> {
    let mut losses = (0..book.width).filter(|&market| baseline.loss[market] > 0);
    let market = losses.next().ok_or(Error::DefaultCharge)?;
    require!(losses.next().is_none(), Error::UnsupportedBook);
    let mut debtors = Vec::new();
    let mut winners = Vec::new();
    for (member, row) in book.rows.iter().enumerate() {
        let cell = row.cells[market];
        if cell.claim == 0 {
            continue;
        }
        // This certificate uses the uncoupled market optimum. Other columns can
        // contain trading positions, but the target cannot exchange payments with them.
        require!(
            row.cells
                .iter()
                .enumerate()
                .all(|(column, other)| column == market || other.claim == 0),
            Error::UnsupportedBook
        );
        if cell.lots == 0 {
            continue;
        }
        let id = episode.member_ids[member];
        if cell.claim < 0 {
            let budget = book.uninsured_budget(baseline, member, market)?;
            if budget > 0 {
                debtors.push(Debtor {
                    id,
                    lots: cell.lots,
                    budget,
                });
            }
        } else if cell.eligible > 0 {
            let (_, _, frozen) = episode
                .capacities
                .iter()
                .find(|(index, column, _)| *index == member && *column == market)
                .ok_or(Error::DefaultCharge)?;
            require!(
                frozen.eligible == u64::from(cell.eligible),
                Error::DefaultCharge
            );
            let rate = checked(frozen.lot_rate(cell.lots.unsigned_abs()))?;
            let face = frozen.eligible.min(cell.claim as u64 / book.claim_scale);
            winners.push(Winner {
                id,
                lots: cell.lots,
                face,
                rate,
            });
        }
    }
    let plan = checked(select(episode.venue, episode.ordinal, &debtors, &winners))?
        .ok_or(Error::UnsupportedBook)?;
    require!(plan.total > 0, Error::DefaultCharge);
    let mut member_deltas = vec![0i64; book.rows.len()];
    let mut matches = Vec::with_capacity(plan.pairs.len());
    for pair in plan.pairs {
        let index = |id| {
            episode
                .member_ids
                .binary_search(&id)
                .map_err(|_| Error::DefaultRoster)
        };
        let charge = i64::try_from(pair.charge).map_err(|_| Error::UnsupportedBook)?;
        member_deltas[index(pair.debtor)?] += charge;
        member_deltas[index(pair.winner)?] -= charge;
        matches.push((episode.market_ids[market], pair));
    }
    Ok(Distribution {
        market,
        total: plan.total,
        member_deltas,
        matches,
    })
}

pub(super) fn check_recovery(
    book: &Book,
    baseline: &Flow,
    terminal: &Flow,
    pairs: &[Pair],
    charges: &Columns,
) -> Result<()> {
    // Every atom of the maximum physical charge must reduce actual loss. The
    // independence check makes all candidate charges neutral to foreign claims.
    require!(baseline.spent == terminal.spent, Error::DefaultCharge);
    for market in 0..book.width {
        let starting = u128::from(baseline.loss[market]) * u128::from(terminal.unit);
        let ending = u128::from(terminal.loss[market]) * u128::from(baseline.unit);
        let improvement =
            u128::from(charges[market]) * u128::from(baseline.unit) * u128::from(terminal.unit);
        require!(
            starting.checked_sub(ending) == Some(improvement),
            Error::DefaultCharge
        );
    }
    require!(
        book.rank(baseline, terminal, pairs, charges).is_some(),
        Error::DefaultCharge
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use clearing_accounting::attribution::LotRate;

    // The debtor owes twelve and owns six. With one winning lot of each size,
    // proportional charges (1,2,3) exhaust the six-atom shortfall in three lots.
    fn settlement(foreign: bool, words: &[u32]) -> Result<Verified> {
        let scale = financial_core::SCALE as i64;
        let mut rows = [(6, -12, -3), (0, 2, 1), (0, 4, 1), (0, 6, 1)].map(
            |(cash, claim, lots): (u64, i64, i64)| Member {
                cash,
                cells: vec![
                    Cell {
                        claim: claim * scale,
                        lots,
                        eligible: claim.max(0) as u32,
                    },
                    Cell::default(),
                    Cell::default(),
                    Cell::default(),
                ],
            },
        );
        if foreign {
            rows[1].cells[2].claim = -scale;
            rows[2].cells[2].claim = scale;
        }
        let capacities = [2, 4, 6]
            .into_iter()
            .enumerate()
            .map(|(index, gain)| {
                let rate = LotRate {
                    numerator: gain,
                    denominator: 1,
                };
                (
                    index + 1,
                    0,
                    FrozenCapacity::from_frozen_rate(rate, 1, i128::from(gain) * i128::from(scale))
                        .unwrap(),
                )
            })
            .collect::<Vec<_>>();
        verify_scaled_frozen_book(
            rows.into(),
            &[0; 4],
            &[0; 4],
            &RatesProof {
                selected: INVENTORY_PLAN,
                denominator: 2,
                numerators: words.to_vec(),
            },
            Episode {
                venue: &[0; 32],
                ordinal: 1,
                member_ids: &[10, 25, 44, 68],
                market_ids: &[0, 1, 2, 258],
                capacities: &capacities,
            },
        )
    }

    #[test]
    fn several_debtors_share_one_market_without_reusing_inventory() {
        let scale = financial_core::SCALE as i64;
        let ids = [10, 12, 15, 20, 22, 24];
        let mut capacities = Vec::new();
        let rows = (0..ids.len())
            .map(|member| {
                let debtor = member < 3;
                let (cash, claim, lots, eligible) =
                    if debtor { (4, -6, -1, 0) } else { (0, 6, 1, 6) };
                if !debtor {
                    let rate = LotRate {
                        numerator: 6,
                        denominator: 1,
                    };
                    capacities.push((
                        member,
                        2,
                        FrozenCapacity::from_frozen_rate(rate, 1, i128::from(6 * scale)).unwrap(),
                    ));
                }
                Member {
                    cash,
                    cells: vec![
                        Cell::default(),
                        Cell::default(),
                        Cell {
                            claim: claim * scale,
                            lots,
                            eligible,
                        },
                    ],
                }
            })
            .collect();
        let result = verify_scaled_frozen_book(
            rows,
            &[0; 3],
            &[0; 3],
            &RatesProof {
                selected: INVENTORY_PLAN,
                denominator: 3,
                numerators: vec![3, 3, 2, 3, 3, 3],
            },
            Episode {
                venue: &[3; 32],
                ordinal: 1,
                member_ids: &ids,
                market_ids: &[0, 1, 258],
                capacities: &capacities,
            },
        )
        .unwrap();
        assert_eq!(result.cash, [0, 0, 0, 4, 4, 4]);
        let mut debtors = Vec::new();
        let mut winners = Vec::new();
        for (market, matched) in result.inventory_pairs {
            assert_eq!((market, matched.charge, matched.matched), (258, 2, 1));
            debtors.push(matched.debtor);
            winners.push(matched.winner);
        }
        debtors.sort_unstable();
        winners.sort_unstable();
        assert_eq!(debtors, ids[..3]);
        assert_eq!(winners, ids[3..]);
    }

    #[test]
    fn three_winning_makers_share_the_loss_in_proportion_to_unpaid_gain() {
        let plan = settlement(false, &[1, 2, 2, 2, 2, 2, 2, 2]).unwrap();
        assert_eq!(plan.checked_plans, 2);
        let mut matched = plan.inventory_pairs.clone();
        matched.sort_by_key(|(_, pair)| pair.winner);
        assert_eq!(
            matched
                .iter()
                .map(|(market, pair)| (
                    *market,
                    pair.debtor,
                    pair.winner,
                    pair.charge,
                    pair.matched
                ))
                .collect::<Vec<_>>(),
            [(0, 10, 25, 1, 1), (0, 10, 44, 2, 1), (0, 10, 68, 3, 1)]
        );
        assert_eq!(plan.cash, [0, 1, 2, 3]);
        assert_eq!(plan.charges, [6, 0, 0, 0, 0, 0, 0, 0]);
        assert_eq!(plan.spent, [0; WIDTH]);
        assert_eq!(
            plan.postings
                .iter()
                .map(|row| row.claim_delta[0])
                .collect::<Vec<_>>(),
            [6, -1, -2, -3]
        );
        assert_eq!(
            plan.postings
                .iter()
                .map(|row| row.movement[0])
                .collect::<Vec<_>>(),
            [-6, 1, 2, 3]
        );
        assert!(settlement(false, &[1, 2, 2, 2, 1, 2, 2, 2]).is_err());
        assert!(settlement(false, &[1, 2, 2, 2, 2, 2, 2, 2, 0]).is_err());
        assert!(matches!(
            settlement(true, &[1, 2, 2, 2, 2, 2, 2, 2]),
            Err(Error::UnsupportedBook)
        ));
    }
}
