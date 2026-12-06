use super::*;
use maker_interface::{canonical::ExecutionCurve, routing::Allocation, QuoteError};
use r02_admission::Evaluator;
use rivalt_v03_core::routing::Quote;

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct ResearchMenu {
    pub gross_limit: u64,
    // Zero authenticates the registered binding book. Positive values select a lane's extension.
    pub generations: Vec<u64>,
    pub vectors: Vec<[u64; 3]>,
}

#[event]
pub struct MenuCommitted {
    pub trader: Address,
    pub nonce: u64,
    pub lots: [u64; 3],
    pub gross: [u64; 3],
}

pub(crate) fn execute(
    ctx: &mut Context<ExecuteMarket>,
    intent: RouteIntent,
    menu: ResearchMenu,
) -> Result<()> {
    require!(
        solana_instruction::syscalls::get_stack_height() == 1,
        Fault::SignedOrder
    );
    let n = intent.candidates.len();
    require!(
        menu.generations.len() == n && (1..=16).contains(&menu.vectors.len()),
        Fault::SignedOrder
    );
    for (i, v) in menu.vectors.iter().enumerate() {
        require!(
            n <= v.len()
                && v[n..].iter().all(|z| *z == 0)
                && v.iter().filter(|z| **z != 0).count() <= 2
                && v.iter().try_fold(0u64, |s, z| s.checked_add(*z)) == Some(intent.quantity)
                && !menu.vectors[..i].contains(v),
            Fault::SignedOrder
        );
    }
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let signer = *ctx.accounts.signer.address();
    run_order_inner(
        &mut a,
        &mut ctx.accounts,
        intent,
        false,
        signer,
        None,
        Some(&menu),
    )
}

#[inline(never)]
pub(super) fn select<const N: usize>(
    a: &mut Accounts,
    c: &ExecuteMarket,
    intent: &RouteIntent,
    now: Publication,
    trader: &Trader,
    nominees: &[Box<Nominee>],
    menu: &ResearchMenu,
    origins: &mut [Option<(u64, u64)>; 3],
) -> Result<Box<selection::Selected<N>>> {
    let limits = Limits {
        candidates: core::array::from_fn(|i| intent.candidates[i].epochs()),
        buy: intent.buy,
        quantity: intent.quantity,
        all_in: intent.all_in,
        max_fee: intent.max_fee,
        execution: Execution::Best,
    };
    let restricted = if c.risk.settlement_status != 0 {
        core::slice::from_ref(&c.market.id)
    } else {
        &[]
    };
    let mut eval = Evaluator::<N>::new(
        c.market.id,
        c.budget.maker_stress_bps,
        limits,
        trader.participant(c.record.financial),
        core::array::from_fn(|i| nominees[i].participant(restricted)),
    );
    let domains = eval.verified_domains().ok_or(Fault::IncompletePortfolio)?;
    meter("R025 prepared");
    let mut points: Vec<Vec<(u64, u64)>> = Vec::with_capacity(N);
    for (i, m) in nominees.iter().enumerate() {
        let offer = m.offer(now, intent.buy);
        require!(
            offer.current == intent.candidates[i].epochs(),
            Fault::MakerBinding
        );
        let mut sizes = Vec::new();
        for vector in &menu.vectors {
            let q = vector[i];
            if q > 0 && domains[i].is_some_and(|(l, h)| l <= q && q <= h) && !sizes.contains(&q) {
                sizes.push(q);
            }
        }
        sizes.sort_unstable();
        let mut table = Vec::new();
        if menu.generations[i] == 0 {
            if offer.live {
                let curve = ExecutionCurve::new_with_ttl(
                    offer.shape,
                    offer.anchor,
                    u8::from(!intent.buy),
                    m.position.core.q,
                    offer.consumed,
                    800,
                )
                .map_err(|_| Fault::MakerBinding)?;
                for q in sizes {
                    match curve.quote(q) {
                        Ok((gross, _)) => table.push((q, gross)),
                        Err(QuoteError::Capacity) => {}
                        Err(_) => return Err(Fault::MakerBinding.into()),
                    }
                }
            }
        } else {
            table = surfaces::points(a, c, m, intent, now, menu, i, &sizes, &mut origins[i])?;
        }
        points.push(table);
    }
    meter("R025 quoted");
    let mut best: Option<(Allocation, [Quote; N])> = None;
    for &v in &menu.vectors {
        let mut amounts = [0; 3];
        let mut available = true;
        for i in 0..N {
            if v[i] != 0 {
                if let Some((_, gross)) = points[i].iter().find(|(q, _)| *q == v[i]) {
                    amounts[i] = *gross;
                } else {
                    available = false;
                    break;
                }
            }
        }
        if !available {
            continue;
        }
        let quotes = core::array::from_fn(|i| Quote {
            candidate: intent.candidates[i].epochs(),
            live: true,
            lots: v[i],
            gross_atoms: amounts[i],
        });
        match eval.check(quotes) {
            Ok(t) => {
                if (intent.buy && t.gross_atoms > menu.gross_limit)
                    || (!intent.buy && t.gross_atoms < menu.gross_limit)
                {
                    continue;
                }
                let route = Allocation {
                    lots: v,
                    amounts,
                    gross: t.gross_atoms,
                    fee: t.fee_atoms,
                    all_in: t.all_in_atoms,
                };
                if best
                    .as_ref()
                    .is_none_or(|(old, _)| route.better(*old, u8::from(!intent.buy)))
                {
                    best = Some((route, quotes));
                }
            }
            Err(
                rivalt_v03_core::Error::Minimum
                | rivalt_v03_core::Error::Debt
                | rivalt_v03_core::Error::Bounds,
            ) => {}
            Err(_) => return Err(Fault::MakerBinding.into()),
        }
    }
    let (allocation, quotes) = best.ok_or(Fault::QuoteUnavailable)?;
    meter("R025 ranked");
    let fills = eval.winner(quotes).map_err(|_| Fault::MakerBinding)?;
    require!(
        fills.totals.gross_atoms == allocation.gross
            && fills.totals.fee_atoms == allocation.fee
            && fills.totals.all_in_atoms == allocation.all_in,
        Fault::MakerBinding
    );
    meter("R025 planned");
    Ok(Box::new(selection::Selected { allocation, fills }))
}

pub(super) fn meter(label: &str) {
    solana_msg::sol_log(label);
    #[cfg(target_os = "solana")]
    unsafe {
        solana_msg::syscalls::sol_log_compute_units_()
    };
}
#[event]
pub struct SurfaceRead {
    pub trader: Address,
    pub nonce: u64,
    pub maker: u32,
    pub family: u8,
    pub surface_generation: u64,
    pub publication: Address,
    pub sequence: u64,
    pub shape: u64,
}
