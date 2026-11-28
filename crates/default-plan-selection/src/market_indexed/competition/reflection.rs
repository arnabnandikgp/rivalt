//! Compare two already-ranked plans under one complete market and member reflection.
use super::super::rounding::{baseline_cash, Rounded};
use super::*;

type Outcome<'a> = (&'a Flow, &'a Rounded, usize);

fn same_amount(left: u64, left_unit: u64, right: u64, right_unit: u64) -> bool {
    u128::from(left) * u128::from(right_unit) == u128::from(right) * u128::from(left_unit)
}

pub(super) fn matches(
    book: &Book,
    witness: &Reflection,
    dimensions: &[Dimension],
    pairs: &[Pair],
    baseline: &Flow,
    selected: Outcome,
    other: Outcome,
) -> Result<bool> {
    let [first, second] = dimensions else {
        return Ok(false);
    };
    if witness.columns != [first.market, second.market] || first.total != second.total {
        return Ok(false);
    }
    let (left, paid, chosen) = selected;
    let (right, rival_paid, rival) = other;
    if left.spent != right.spent {
        return Ok(false);
    }
    let baseline_paid = baseline_cash(book, baseline)?;
    for market in 0..book.width {
        let peer_market = witness.column(market);
        if book.reserves[market] != book.reserves[peer_market]
            || book.pools[market] != book.pools[peer_market]
            || baseline.spent[market] != baseline.spent[peer_market]
            || baseline.loss[market] != baseline.loss[peer_market]
            || left.spent[market] != right.spent[peer_market]
            || !same_amount(
                left.loss[market],
                left.unit,
                right.loss[peer_market],
                right.unit,
            )
        {
            return Ok(false);
        }
        for (index, member) in book.rows.iter().enumerate() {
            let peer = witness.peers[index];
            let original = member.cells[market];
            let reflected = book.rows[peer].cells[peer_market];
            if member.cash != book.rows[peer].cash
                || original.lots != reflected.lots
                || original.claim != reflected.claim
                || original.eligible != reflected.eligible
                || baseline.payments[index][market] != baseline.payments[peer][peer_market]
                || baseline_paid.payments[index][market]
                    != baseline_paid.payments[peer][peer_market]
                || baseline_paid.cash[index] != baseline_paid.cash[peer]
                || !same_amount(
                    left.payments[index][market],
                    left.unit,
                    right.payments[peer][peer_market],
                    right.unit,
                )
                || !same_amount(left.cash[index], left.unit, right.cash[peer], right.unit)
                || paid.payments[index][market] != rival_paid.payments[peer][peer_market]
                || paid.cash[index] != rival_paid.cash[peer]
            {
                return Ok(false);
            }
        }
    }
    for (source, destination) in [(first, second), (second, first)] {
        if witness.peers[pairs[source.market].debtor] != pairs[destination.market].debtor {
            return Ok(false);
        }
        let a = source.choice(chosen).ok_or(Error::DefaultCharge)?;
        let b = destination.choice(rival).ok_or(Error::DefaultCharge)?;
        if source.has_second != destination.has_second || a.deviation != b.deviation {
            return Ok(false);
        }
        let count = if source.has_second { 2 } else { 1 };
        for index in 0..count {
            let peer = witness.peers[source.winners[index]];
            let Some(matched) = destination.winners[..count]
                .iter()
                .position(|&winner| winner == peer)
            else {
                return Ok(false);
            };
            if a.charges[index] != b.charges[matched] || a.lots[index] != b.lots[matched] {
                return Ok(false);
            }
        }
    }
    Ok(true)
}
