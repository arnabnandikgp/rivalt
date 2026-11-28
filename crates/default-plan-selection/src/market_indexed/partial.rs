//! Prove that increasing a single charge would underpay a protected market.
//! All amounts in this proof are integral claims from the authenticated book.
use super::*;

/// Upper bound on incoming payments outside the charged market, even if every
/// other market pays the member in full.
fn other_resources(row: &Member, charged: usize) -> u64 {
    u64::from(row.cash)
        + row
            .cells
            .iter()
            .enumerate()
            .filter(|(m, _)| *m != charged)
            .map(|(_, cell)| cell.claim.max(0) as u64)
            .sum::<u64>()
}

fn other_debts(book: &Book, market: usize, excluded: usize) -> u64 {
    book.rows
        .iter()
        .enumerate()
        .filter(|(i, _)| *i != excluded)
        .map(|(_, row)| row.cells[market].claim.min(0).unsigned_abs())
        .sum()
}

fn excludes_larger_charge(
    book: &Book,
    baseline: &Flow,
    contest: &competition::Contest,
    next: u64,
) -> bool {
    let market = contest.market;
    let winner = &book.rows[contest.first];
    let gain = winner.cells[market].claim as u64 - next;
    let face = book.starting_face[market] - next;
    let backing = book.pools[market]
        + book.reserves[market]
        + other_debts(book, market, contest.debtor)
        + other_resources(&book.rows[contest.debtor], market);
    let winner_cash = other_resources(winner, market);
    (0..book.width).any(|foreign| {
        if winner.cells[foreign].claim >= 0 {
            return false;
        }
        let promised = u128::from(book.starting_face[foreign]) * u128::from(baseline.unit)
            - u128::from(baseline.loss[foreign]);
        let outside = book.pools[foreign]
            + baseline.spent[foreign]
            + other_debts(book, foreign, contest.first)
            + winner_cash;
        let missing = promised.saturating_sub(u128::from(outside) * u128::from(baseline.unit));
        // The winner receives at most backing*(gain-q)/(face-q), a
        // nonincreasing fraction since its claim is part of the market face.
        // A strict shortfall at the very next atom excludes all larger charges.
        missing > 0
            && (face == 0
                || u128::from(backing) * u128::from(gain) * u128::from(baseline.unit)
                    < missing * u128::from(face))
    })
}

#[inline(never)]
pub(super) fn verify(
    book: &Book,
    baseline: &Flow,
    pairs: &[Pair],
    charges: &mut Columns,
    contest: &competition::Contest,
    episode: Episode,
    words: &mut &[u32],
) -> Result<Flow> {
    let ([0, amount], remaining) = words.split_first_chunk::<2>().ok_or(Error::Incomplete)? else {
        return Err(Error::DefaultCharge);
    };
    *words = remaining;
    let charge = u64::from(*amount);
    let market = contest.market;
    require!(
        charge > 0 && charge < pairs[market].maximum,
        Error::DefaultCharge
    );
    let capacity = episode
        .capacities
        .iter()
        .find(|(member, m, _)| *member == contest.first && *m == market)
        .ok_or(Error::DefaultCharge)?;
    let lots = book.rows[contest.first].cells[market].lots.unsigned_abs();
    let rate = checked(capacity.2.lot_rate(lots))?;
    require!(
        charge <= capacity.2.eligible
            && checked(rate.matched(charge))?
                <= lots.min(book.rows[contest.debtor].cells[market].lots.unsigned_abs()),
        Error::DefaultCharge
    );
    require!(
        excludes_larger_charge(book, baseline, contest, charge + 1),
        Error::DefaultCharge
    );
    charges[market] = charge;
    let mut terminal = Flow::empty(book.rows.len());
    book.read_plan(words, 0, pairs, charges, &mut terminal)?;
    require!(words.is_empty(), Error::Incomplete);
    // No smaller charge can recover this many atoms. The normal ranking and
    // final rounding still check the other markets and each protected creditor.
    let residual = baseline.loss[market]
        .checked_sub(charge * baseline.unit)
        .ok_or(Error::DefaultCharge)?;
    require!(
        u128::from(terminal.loss[market]) * u128::from(baseline.unit)
            <= u128::from(residual) * u128::from(terminal.unit)
            && book.rank(baseline, &terminal, pairs, charges).is_some(),
        Error::DefaultCharge
    );
    Ok(terminal)
}

#[cfg(test)]
mod tests {
    use super::*;
    use clearing_accounting::attribution::LotRate;

    #[test]
    fn partial_charge_protects_the_eight_atom_foreign_payment() {
        let mut rows: Vec<_> = [
            (20, [-40, 0, 0]),
            (0, [20, -8, 0]),
            (0, [20, 0, 0]),
            (0, [0, 8, 0]),
        ]
        .into_iter()
        .map(|(cash, claims)| Member {
            cash,
            cells: claims
                .map(|claim| Cell {
                    claim,
                    ..Cell::default()
                })
                .to_vec(),
        })
        .collect();
        rows[0].cells[0].lots = -1;
        rows[1].cells[0].lots = 1;
        rows[1].cells[0].eligible = 20;
        let capacity = FrozenCapacity::from_frozen_rate(
            LotRate {
                numerator: 20,
                denominator: 1,
            },
            1,
            20 * SCALE,
        )
        .unwrap();
        let capacities = [(1, 0, capacity)];
        let episode = Episode {
            venue: &[7; 32],
            ordinal: 1,
            member_ids: &[0, 1, 2, 3],
            market_ids: &[0, 1, 2],
            capacities: &capacities,
        };
        let verify = |amount, frame: &[u32]| {
            let mut numerators = vec![2, 1, 2, 2, 0, amount];
            numerators.extend_from_slice(frame);
            verify_frozen_book(
                &rows,
                &[0; 3],
                &[0; 3],
                &RatesProof {
                    denominator: 0,
                    selected: 1,
                    numerators,
                },
                episode,
            )
        };
        let plan = verify(6, &[17, 10, 17, 17]).unwrap();
        assert_eq!(plan.cash, [0, 0, 12, 8]);
        assert_eq!(plan.checked_plans, 2);
        assert_eq!(plan.charges[..3], [6, 0, 0]);
        // q=5 is safe but inferior. q=7 would leave the ETH creditor short.
        assert!(verify(5, &[7, 4, 7, 7]).is_err());
        assert!(verify(7, &[66, 40, 65, 66]).is_err());
        assert!(verify(6, &[17, 10, 17, 16]).is_err());
    }
}
