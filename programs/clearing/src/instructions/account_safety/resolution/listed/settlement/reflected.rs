//! Authenticate the market labels and complete member permutation before comparing payouts.
use super::*;

const REFLECTED_PLAN: u8 = 0x80;

pub(super) fn decode(
    selected: u8,
    denominator: u32,
    mut numerators: Vec<u32>,
    markets: &[FrozenListedMarket],
    count: usize,
) -> Result<(RatesProof, Option<Reflection>)> {
    let ordinal = selected & !REFLECTED_PLAN;
    let reflection = if selected != ordinal {
        require!(
            denominator == 0 && (1..=16).contains(&ordinal) && numerators.len() > count + 1,
            ClearingError::Resolution
        );
        let header = numerators[0];
        let labels = [header as u16, (header >> 16) as u16];
        let column = |label| {
            markets
                .binary_search_by_key(&label, |market| market.market)
                .map_err(|_| ClearingError::Resolution)
        };
        let columns = [column(labels[0])?, column(labels[1])?];
        let witness = Reflection {
            columns,
            peers: numerators[1..=count].iter().map(|&v| v as usize).collect(),
        };
        witness
            .validate(markets.len(), count)
            .map_err(|_| ClearingError::Resolution)?;
        let [first, second] = columns.map(|m| &markets[m]);
        // Retained fees stay in their individual ledgers. Both ledgers, including
        // their fee carries, must still match the original frozen bytes at application.
        require!(
            first.reference == second.reference
                && first.funding == second.funding
                && first.settlement == second.settlement
                && first.insurance == second.insurance
                && first.gross_lots == second.gross_lots,
            ClearingError::Resolution
        );
        numerators.drain(..=count);
        Some(witness)
    } else {
        None
    };
    Ok((
        RatesProof {
            selected: ordinal,
            denominator,
            numerators,
        },
        reflection,
    ))
}

pub(super) fn check_bases(witness: &Reflection, bases: &[Vec<Attribution>]) -> Result<()> {
    for (member, row) in bases.iter().enumerate() {
        let other = &bases[witness.peers[member]];
        require!(
            row.iter()
                .enumerate()
                .all(|(market, entry)| *entry == other[witness.column(market)]),
            ClearingError::Resolution
        );
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fees_can_differ_but_insurance_and_marks_must_match() {
        let markets = [0, 1, 258].map(|market| FrozenListedMarket {
            market,
            reference: 100,
            insurance: 1,
            fees: if market == 0 { 4 } else { 3 },
            ..Default::default()
        });
        let read = |markets: &[FrozenListedMarket], peers: [u32; 2]| {
            decode(0x81, 0, vec![1 << 16, peers[0], peers[1], 5], markets, 2)
        };
        let (proof, reflection) = read(&markets, [1, 0]).unwrap();
        assert_eq!((proof.selected, proof.numerators), (1, vec![5]));
        assert_eq!(reflection.unwrap().peers, [1, 0]);
        assert!(read(&markets, [1, 1]).is_err());
        let mut different = markets;
        different[0].insurance += 1;
        assert!(read(&different, [1, 0]).is_err());
        different[0].insurance -= 1;
        different[0].reference += 1;
        assert!(read(&different, [1, 0]).is_err());
    }
}
