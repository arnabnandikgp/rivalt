//! Settle a connected book of flat, whole-atom claims at par. Every affected
//! member can pay from its cash and receipts that have already been funded. Clearing
//! authenticates the complete roster and the settled markets' pools.
use super::alloc::{vec, vec::Vec};
use super::{Cell, Error, Member, Result, MAX_MEMBER_ROWS, WIDTH};
use clearing_accounting::SCALE;

pub struct BackedClosedClaims {
    pub markets: u16,
    /// None leaves a member entirely untouched, including its orders and entries.
    pub cash: Vec<Option<u64>>,
}

/// A nonzero lot connects a member to its market even when its current claim is
/// zero. Inspect all columns and all financial members before using any cash.
pub fn backed_closed_claims(
    rows: &[Member],
    pools: &[u64],
    target: usize,
    reservations: &[bool],
) -> Result<BackedClosedClaims> {
    if rows.is_empty()
        || rows.len() > MAX_MEMBER_ROWS
        || target >= rows.len()
        || !(1..=WIDTH).contains(&pools.len())
        || reservations.len() != rows.len()
        || rows.iter().any(|r| r.cells.len() != pools.len() || r.cash > clearing_accounting::MAX_CASH)
    {
        return Err(Error::DefaultRoster);
    }
    let exposure = |cells: &[Cell]| {
        cells.iter().enumerate().fold(0u16, |bits, (index, cell)| {
            if cell.lots != 0 || cell.claim != 0 {
                bits | (1 << index)
            } else {
                bits
            }
        })
    };
    let masks: Vec<_> = rows.iter().map(|r| exposure(&r.cells)).collect();
    let debtor = &rows[target];
    let debt: i128 = debtor
        .cells
        .iter()
        .map(|c| -i128::from(c.claim.min(0)))
        .sum();
    if debtor.cells.iter().any(|c| c.lots != 0) || debt <= i128::from(debtor.cash) * SCALE {
        return Err(Error::DefaultCharge);
    }
    let mut markets = masks[target];
    loop {
        let next = masks
            .iter()
            .filter(|mask| **mask & markets != 0)
            .fold(markets, |joined, mask| joined | mask);
        if next == markets {
            break;
        }
        markets = next;
    }
    let mut cash: Vec<_> = rows.iter().map(|row| row.cash).collect();
    let mut available = pools.to_vec();
    let mut owed = vec![0u64; rows.len()];
    let mut face = [0u64; WIDTH];
    let mut net = [0i128; WIDTH];
    let mut debtors = 0usize;
    for (index, row) in rows.iter().enumerate() {
        if masks[index] & markets == 0 {
            continue;
        }
        if reservations[index] || row.cells.iter().any(|cell| cell.lots != 0) {
            return Err(Error::UnsupportedBook);
        }
        for (market, cell) in row.cells.iter().enumerate() {
            let claim = i128::from(cell.claim);
            if claim % SCALE != 0 {
                return Err(Error::UnsupportedBook);
            }
            let atoms = claim / SCALE;
            net[market] += atoms;
            face[market] += atoms.max(0) as u64;
            owed[index] += (-atoms.min(0)) as u64;
        }
        if owed[index] > 0 {
            debtors += 1;
        }
    }
    for (market, pool) in pools.iter().enumerate() {
        if markets & (1 << market) != 0 && net[market] != i128::from(*pool) {
            return Err(Error::DefaultRoster);
        }
    }
    // Each pass collects a debtor's entire gross debt or pays every creditor
    // of a fully funded market. A cashless cycle cannot bootstrap a payment.
    let mut unpaid = markets;
    while debtors != 0 || unpaid != 0 {
        let before = (debtors, unpaid);
        for (index, row) in rows.iter().enumerate() {
            if owed[index] == 0 || cash[index] < owed[index] {
                continue;
            }
            cash[index] -= owed[index];
            for (market, cell) in row.cells.iter().enumerate() {
                available[market] += cell.claim.min(0).unsigned_abs() / SCALE as u64;
            }
            owed[index] = 0;
            debtors -= 1;
        }
        for market in 0..pools.len() {
            if unpaid & (1 << market) == 0 || available[market] != face[market] {
                continue;
            }
            for (index, row) in rows.iter().enumerate() {
                cash[index] += row.cells[market].claim.max(0) as u64 / SCALE as u64;
            }
            available[market] = 0;
            unpaid &= !(1 << market);
        }
        if before == (debtors, unpaid) {
            return Err(Error::DefaultCharge);
        }
    }
    let cash: Vec<_> = cash
        .into_iter()
        .zip(masks)
        .map(|(balance, mask)| {
            if balance > clearing_accounting::MAX_CASH {
                return Err(Error::UnsupportedBook);
            }
            Ok((mask & markets != 0).then_some(balance))
        })
        .collect::<Result<_>>()?;
    Ok(BackedClosedClaims { markets, cash })
}

#[cfg(test)]
mod tests {
    use super::*;
    fn row(cash: u64, values: [(i64, i64); 3]) -> Member {
        Member {
            cash,
            cells: values
                .map(|(claim, lots)| Cell {
                    claim: claim * SCALE as i64,
                    lots,
                    eligible: 0,
                })
                .to_vec(),
        }
    }

    #[test]
    fn funded_eth_debt_pays_btc_while_two_sol_positions_survive() {
        let mut rows = [
            row(0, [(-3, 0), (3, 0), (0, 0)]),
            row(0, [(3, 0), (0, 0), (0, 0)]),
            row(3, [(0, 0), (-3, 0), (0, 0)]),
            row(8, [(0, 0), (0, 0), (0, 1)]),
            row(7, [(0, 0), (0, 0), (0, -1)]),
        ];
        let result =
            backed_closed_claims(&rows, &[0; 3], 0, &[false, false, false, true, true]).unwrap();
        assert_eq!(result.markets, 3);
        assert_eq!(result.cash, [Some(0), Some(3), Some(0), None, None]);
        rows[2].cash = 5_000_000_000;
        rows[3].cash = 6_000_000_000;
        let large = backed_closed_claims(&rows, &[0; 3], 0, &[false; 5]).unwrap();
        assert_eq!(large.cash, [Some(0), Some(3), Some(4_999_999_997), None, None]);
        rows[2].cash = 2;
        assert!(backed_closed_claims(&rows, &[0; 3], 0, &[false; 5]).is_err());
        rows[2].cash = 3;
        rows[2].cells[2].lots = 1;
        assert!(backed_closed_claims(&rows, &[0; 3], 0, &[false; 5]).is_err());
    }

    #[test]
    fn late_member_can_fund_a_chain_without_a_member_index_bitmask() {
        let mut rows: Vec<_> = (0..27).map(|_| row(7, [(0, 0); 3])).collect();
        rows[16] = row(0, [(-4, 0), (4, 0), (0, 0)]);
        rows[23] = row(0, [(4, 0), (0, 0), (0, 0)]);
        rows[26] = row(4, [(0, 0), (-4, 0), (0, 0)]);
        let settled = backed_closed_claims(&rows, &[0; 3], 16, &[false; 27]).unwrap();
        let mut expected = vec![None; 27];
        expected[16] = Some(0);
        expected[23] = Some(4);
        expected[26] = Some(0);
        assert_eq!(settled.cash, expected);
        rows[26].cash = 3;
        assert!(matches!(backed_closed_claims(&rows, &[0; 3], 16, &[false; 27]), Err(Error::DefaultCharge)));
    }

    #[test]
    fn reciprocal_claims_alone_cannot_fund_the_first_payment() {
        let mut rows = [
            row(0, [(-3, 0), (3, 0), (0, 0)]),
            row(0, [(3, 0), (-3, 0), (0, 0)]),
            row(8, [(0, 0), (0, 0), (0, 1)]),
            row(7, [(0, 0), (0, 0), (0, -1)]),
        ];
        assert!(matches!(
            backed_closed_claims(&rows, &[0; 3], 0, &[false; 4]),
            Err(Error::DefaultCharge)
        ));
        rows[1].cash = 3;
        let funded = backed_closed_claims(&rows, &[0; 3], 0, &[false; 4]).unwrap();
        assert_eq!(funded.cash, [Some(0), Some(3), None, None]);
    }

    #[test]
    fn closure_includes_all_creditors_and_preserves_fractional_claims() {
        let mut rows = [
            row(0, [(-4, 0), (4, 0), (0, 0)]),
            row(2, [(3, 0), (0, 0), (-2, 0)]),
            row(4, [(0, 0), (-4, 0), (0, 0)]),
            row(0, [(2, 0), (0, 0), (2, 0)]),
        ];
        let result = backed_closed_claims(&rows, &[1, 0, 0], 0, &[false; 4]).unwrap();
        assert_eq!(result.markets, 7);
        assert_eq!(result.cash, [Some(0), Some(3), Some(0), Some(4)]);
        assert!(backed_closed_claims(&rows[..3], &[1, 0, 0], 0, &[false; 3]).is_err());
        assert!(backed_closed_claims(&rows, &[1, 0, 0], 0, &[false, true, false, false]).is_err());
        rows[0].cells[0].claim += 1;
        rows[3].cells[0].claim -= 1;
        assert!(backed_closed_claims(&rows, &[1, 0, 0], 0, &[false; 4]).is_err());
    }
}
