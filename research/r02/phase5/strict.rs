/// Keep the registered-book search order, work budget and refusal behavior.
#[inline(never)]
fn cached_best<const N: usize>(
    market: u32,
    stress: u16,
    limits: &Limits<N>,
    trader: Participant<'_>,
    makers: [Participant<'_>; N],
    books: [Book<'_>; N],
    curves: [Option<ExecutionCurve<'_>>; 3],
) -> Result<Selected<N>, Refusal> {
    let side = u8::from(!limits.buy);
    let order = Order {
        side,
        lots: limits.quantity,
        all_in_limit: limits.all_in,
        max_fee: limits.max_fee,
    };
    let mut cache = r02_admission::Evaluator::new(market, stress, *limits, trader, makers);
    let quotes = |allocation: &Allocation| {
        core::array::from_fn(|i| Quote {
            candidate: books[i].current,
            live: books[i].live,
            lots: allocation.lots[i],
            gross_atoms: allocation.amounts[i],
        })
    };
    let allocation = select_for_clearing(order, curves, |a| match cache.check(quotes(a)) {
        Ok(_) => Ok(true),
        Err(Finance::Minimum | Finance::Debt | Finance::Bounds) => Ok(false),
        Err(e) => Err(Refusal::Finance(e)),
    })?
    .ok_or(Refusal::NoFill)?;
    let fills = cache
        .winner(quotes(&allocation))
        .map_err(Refusal::Finance)?;
    if (allocation.gross, allocation.fee, allocation.all_in)
        != (
            fills.totals.gross_atoms,
            fills.totals.fee_atoms,
            fills.totals.all_in_atoms,
        )
    {
        return Err(Refusal::Binding);
    }
    Ok(Selected { allocation, fills })
}
