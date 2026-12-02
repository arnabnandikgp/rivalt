//! Atomic wallet-signed local execution. Compute the complete financial allocation before writing.
use super::*;
use rivalt_v03_core::{
    risk::{Contribution, Snapshot},
    routing::{
        Candidate, Execution, Fill, Limits, OrderGuard, OrderKind, Participant, Publication,
    },
    Position,
};
mod accounts;
use accounts::{key, Accounts};
mod nominees;
use nominees::Nominee;
type Row = (u32, Position, Snapshot);

impl Slot {
    fn financial(&self) -> Result<Position> {
        Position {
            q: self.q.into(),
            basis: self.basis,
            checkpoint: self.checkpoint,
            trading: self.trading,
            funding: self.funding,
        }
        .validate()
        .map_err(|_| Fault::Arithmetic.into())
    }
    fn apply(&mut self, p: Position) -> Result<()> {
        let q = i64::try_from(p.q).map_err(|_| Fault::Arithmetic)?;
        if self.q != 0 && self.q.signum() != q.signum() {
            advance(&mut self.generation)?;
        }
        self.q = q;
        self.basis = p.basis;
        self.checkpoint = p.checkpoint;
        self.trading = p.trading;
        self.funding = p.funding;
        Ok(())
    }
}
fn contribution(p: Position, cash: u64) -> Result<Contribution> {
    Contribution::isolated(p, cash.into()).map_err(|_| Fault::Arithmetic.into())
}
fn old_membership(
    a: &mut Accounts,
    layout: &RiskLayout,
    r: &ExecutionRecord,
    ip: &Isolated,
) -> Result<()> {
    let c = contribution(ip.core.financial()?, ip.cash)?;
    if let Some(l) = r.checked_old(c, layout)? {
        let idx = a.page(layout.market, r.shard, l)?;
        ticks::verify_member(&a.views[idx], layout, r, l, c)?;
    }
    Ok(())
}
struct Movement {
    shard: u16,
    old: Option<(usize, Location, Contribution, u64)>,
    new: Option<(usize, Location, Contribution)>,
}
impl Movement {
    fn plan(
        a: &mut Accounts,
        layout: &RiskLayout,
        r: &ExecutionRecord,
        ip: &Isolated,
        fill: Fill,
    ) -> Result<Self> {
        let before = contribution(ip.core.financial()?, ip.cash)?;
        let after = contribution(fill.position, fill.cash)?;
        let old = match r.checked_old(before, layout)? {
            Some(l) => Some((
                a.page(layout.market, r.shard, l)?,
                l,
                before,
                r.cohort_generation,
            )),
            None => None,
        };
        let new = match Location::at(after, layout.tick_width)? {
            Some(l) => Some((a.page(layout.market, r.shard, l)?, l, after)),
            None => None,
        };
        Ok(Self {
            shard: r.shard,
            old,
            new,
        })
    }
    fn remove(&self, a: &mut Accounts, layout: &RiskLayout) -> Result<()> {
        if let Some((i, l, c, g)) = self.old {
            ticks::change_cell(&mut a.views[i], layout, self.shard, l, c, false, g)?;
        }
        Ok(())
    }
    fn add(&self, a: &mut Accounts, layout: &RiskLayout) -> Result<Option<(Location, u64)>> {
        if let Some((i, l, c)) = self.new {
            return Ok(Some((
                l,
                ticks::change_cell(&mut a.views[i], layout, self.shard, l, c, true, 0)?,
            )));
        }
        Ok(None)
    }
}
struct Trader {
    isolated: Option<(usize, Isolated)>,
    rows: Vec<Row>,
    slot: Slot,
    cash: u64,
    reserved: u64,
}
impl Trader {
    #[inline(never)]
    fn load(
        a: &mut Accounts,
        ctx: &ExecuteMarket,
        snap: Snapshot,
        now: Publication,
    ) -> Result<Self> {
        let market = ctx.market.id;
        if ctx.margin.mode == 0 {
            let idx = a.lookup(ctx.record.financial, true, Fault::StaleMembership)?;
            let ip: Isolated = a.read(idx)?;
            require!(
                ip.version == VERSION
                    && ip.closed == 0
                    && ip.margin == *ctx.margin.address()
                    && ip.core.market == market
                    && key(&[
                        b"iso",
                        ctx.margin.address().as_ref(),
                        &market.to_le_bytes(),
                        &ip.sub_id.to_le_bytes()
                    ]) == ctx.record.financial,
                Fault::StaleMembership
            );
            old_membership(a, &ctx.layout, &ctx.record, &ip)?;
            let rows = vec![(market, ip.core.financial()?, snap)];
            let slot = ip.core;
            return Ok(Self {
                rows,
                slot,
                cash: ip.cash,
                reserved: slot.reservations,
                isolated: Some((idx, ip)),
            });
        }
        require!(
            ctx.record.financial == *ctx.margin.address()
                && ctx.record.indexed == 0
                && ctx.market.cross_eligible == 1
                && ctx.margin.slots.len() <= CAPACITY,
            Fault::IncompletePortfolio
        );
        let mut rows = Vec::with_capacity(CAPACITY);
        let mut target = None;
        for slot in &ctx.margin.slots {
            let m = slot.market;
            let input = if m == market {
                target = Some(*slot);
                snap
            } else {
                let k = key(&[b"market", &m.to_le_bytes()]);
                let si = a.lookup(
                    key(&[b"mstate", &m.to_le_bytes()]),
                    false,
                    Fault::IncompletePortfolio,
                )?;
                let ri = a.lookup(
                    key(&[b"risk_snap", &ctx.domain.id.to_le_bytes(), &m.to_le_bytes()]),
                    false,
                    Fault::IncompletePortfolio,
                )?;
                let state: MarketState = a.read(si)?;
                let risk: MarketRiskEntry = a.read(ri)?;
                require!(
                    state.version == VERSION
                        && state.market == k
                        && risk.domain == *ctx.domain.address()
                        && risk.market == k
                        && risk.market_id == m,
                    Fault::IncompletePortfolio
                );
                risk.ordinary_snapshot(now, state.revision)?
            };
            rows.push((m, slot.financial()?, input));
        }
        let slot = if let Some(old) = target {
            old
        } else {
            require!(rows.len() < CAPACITY, Fault::Capacity);
            let i = rows
                .binary_search_by_key(&market, |r| r.0)
                .err()
                .ok_or(Fault::IncompletePortfolio)?;
            rows.insert(i, (market, Position::default(), snap));
            Slot {
                market,
                generation: 1,
                ..Default::default()
            }
        };
        Ok(Self {
            isolated: None,
            rows,
            slot,
            cash: ctx.margin.cash,
            reserved: ctx.margin.reserved,
        })
    }
    fn participant(&self, id: Address) -> Participant<'_> {
        Participant {
            id: id.to_bytes(),
            cash: self.cash,
            reserved: self.reserved,
            extra_risk_reservation: 0,
            base_limit: rivalt_v03_core::MAX_LOTS as u64,
            legs: &self.rows,
        }
    }
    fn commit(
        &mut self,
        a: &mut Accounts,
        ctx: &mut ExecuteMarket,
        fill: Fill,
        location: Option<(Location, u64)>,
    ) -> Result<()> {
        self.slot.apply(fill.position)?;
        if let Some((idx, ip)) = &mut self.isolated {
            ip.core = self.slot;
            ip.cash = fill.cash;
            a.write(*idx, ip)?;
            ctx.record.set_location(location);
        } else {
            match ctx
                .margin
                .slots
                .binary_search_by_key(&self.slot.market, |s| s.market)
            {
                Ok(i) => ctx.margin.slots[i] = self.slot,
                Err(i) => ctx.margin.slots.insert(i, self.slot),
            }
            ctx.margin.cash = fill.cash;
        }
        advance(&mut ctx.margin.sequence)?;
        advance(&mut ctx.record.sequence)?;
        advance(&mut ctx.record.order_nonce)
    }
}
fn guard(
    ctx: &ExecuteMarket,
    intent: &RouteIntent,
    explicit: bool,
    trader: &Trader,
    now: Publication,
) -> Result<()> {
    require!(
        intent.schema == VERSION
            && intent.market == ctx.market.id
            && intent.expected_margin_sequence == ctx.margin.sequence
            && (*ctx.signer.address() == ctx.margin.owner
                || (*ctx.signer.address() == ctx.margin.delegate
                    && ctx.margin.delegate_flags & 1 != 0
                    && now.time < ctx.margin.delegate_expiry)),
        Fault::SignedOrder
    );
    let expected = rivalt_v03_core::routing::Domain {
        genesis: ctx.signing.genesis,
        clearing: ID.to_bytes(),
        collateral_domain: ctx.domain.address().to_bytes(),
        signature_version: ctx.signing.signature_version,
        kind: if explicit {
            OrderKind::Explicit
        } else {
            OrderKind::Best
        },
    };
    OrderGuard {
        domain: rivalt_v03_core::routing::Domain {
            genesis: intent.genesis,
            signature_version: intent.signature_version,
            ..expected
        },
        sequence: intent.expected_sequence,
        generation: intent.expected_generation,
        nonce: intent.nonce,
        expiry_slot: intent.expiry_slot,
        expiry_time: intent.expiry_time,
    }
    .verify(
        expected,
        ctx.record.sequence,
        trader.slot.generation,
        ctx.record.order_nonce,
        now,
        Publication {
            slot: ctx.risk.publish_slot,
            time: ctx.risk.publish_time,
        },
        ctx.risk.next_funding_time,
    )
    .map_err(|_| Fault::SignedOrder.into())
}
pub(super) fn execute(
    ctx: &mut Context<ExecuteMarket>,
    intent: RouteIntent,
    explicit: bool,
) -> Result<()> {
    // A forwarded signer alone does not authenticate this instruction's order bytes.
    require!(
        solana_instruction::syscalls::get_stack_height() == 1,
        Fault::SignedOrder
    );
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let now = orders::now()?;
    let c = &mut ctx.accounts;
    require!(
        (1..=3).contains(&intent.candidates.len())
            && intent.candidates.windows(2).all(|x| x[0].id < x[1].id)
            && intent
                .candidates
                .iter()
                .all(|x| explicit || x.exact_lots == 0),
        Fault::SignedOrder
    );
    let snap = c.risk.ordinary_snapshot(now, c.market_state.revision)?;
    let trader = Trader::load(&mut a, c, snap, now)?;
    guard(c, &intent, explicit, &trader, now)?;
    let mut nominees = Vec::with_capacity(intent.candidates.len());
    let mut cache = Vec::new();
    for candidate in &intent.candidates {
        nominees.push(Nominee::load(&mut a, c, candidate.id, snap, &mut cache)?);
    }
    match intent.candidates.len() {
        1 => apply::<1>(&mut a, c, &intent, explicit, now, trader, &mut nominees),
        2 => apply::<2>(&mut a, c, &intent, explicit, now, trader, &mut nominees),
        3 => apply::<3>(&mut a, c, &intent, explicit, now, trader, &mut nominees),
        _ => Err(Fault::SignedOrder.into()),
    }
}
#[inline(never)]
fn choose<const N: usize>(
    c: &ExecuteMarket,
    intent: &RouteIntent,
    explicit: bool,
    now: Publication,
    trader: &Trader,
    nominees: &[Box<Nominee>],
) -> Result<Box<selection::Selected<N>>> {
    let limits = Limits::<N> {
        candidates: core::array::from_fn(|i| intent.candidates[i].epochs()),
        buy: intent.buy,
        quantity: intent.quantity,
        all_in: intent.all_in,
        max_fee: intent.max_fee,
        execution: if explicit {
            Execution::Explicit(core::array::from_fn(|i| intent.candidates[i].exact_lots))
        } else {
            Execution::Best
        },
    };
    let selected = selection::select(
        c.market.id,
        c.budget.maker_stress_bps,
        &limits,
        trader.participant(c.record.financial),
        core::array::from_fn(|i| nominees[i].participant()),
        core::array::from_fn(|i| nominees[i].offer(now, intent.buy)),
    )
    .map_err(|_| Fault::QuoteUnavailable)?;
    Ok(Box::new(selected))
}
#[inline(never)]
fn apply<const N: usize>(
    a: &mut Accounts,
    c: &mut ExecuteMarket,
    intent: &RouteIntent,
    explicit: bool,
    now: Publication,
    mut trader: Trader,
    nominees: &mut [Box<Nominee>],
) -> Result<()> {
    let selected = choose::<N>(c, intent, explicit, now, &trader, nominees)?;
    let lots = selected.allocation.lots;
    let gross = selected.allocation.amounts;
    let mut moves = Vec::with_capacity(3);
    if let Some((_, ip)) = &trader.isolated {
        moves.push((
            N,
            Movement::plan(a, &c.layout, &c.record, ip, selected.fills.trader)?,
        ));
    }
    for (i, m) in nominees.iter().enumerate() {
        if let Some(f) = selected.fills.makers[i] {
            moves.push((i, Movement::plan(a, &c.layout, &m.record, &m.position, f)?));
        }
    }
    let mut shards: Vec<u16> = nominees.iter().map(|n| n.record.shard).collect();
    if trader.isolated.is_some() {
        shards.push(c.record.shard);
    }
    a.validate_extra_pages(&c.layout, &shards)?;
    for (i, m) in nominees.iter().enumerate() {
        if lots[i] != 0 {
            m.confirm(a, *c.market.address(), intent.buy, lots[i], gross[i])?;
        }
    }
    for (_, movement) in &moves {
        movement.remove(a, &c.layout)?;
    }
    let mut locations = [None; 4];
    for (i, movement) in &moves {
        locations[*i] = movement.add(a, &c.layout)?;
    }
    trader.commit(a, c, selected.fills.trader, locations[N])?;
    let mut pieces = Vec::with_capacity(N);
    for (i, m) in nominees.iter_mut().enumerate() {
        if let Some(f) = selected.fills.makers[i] {
            m.commit(a, f, intent.buy, lots[i], locations[i])?;
            emit_position(
                c.market.id,
                m.record.financial,
                &m.position.core,
                m.position.cash,
                m.record.sequence,
            );
        }
        pieces.push(RouteLeg {
            maker: m.registration.id,
            position: m.lane.position,
            lots: lots[i],
            gross: gross[i],
            price_sequence: m.publication.1.sequence,
            depth_epoch: m.lane.depth_epoch,
            structural_epoch: m.publication.0.structural_epoch,
        });
    }
    c.fees
        .accrue(&mut c.ledger, selected.fills.totals.fee_atoms)?;
    emit_position(
        c.market.id,
        c.record.financial,
        &trader.slot,
        selected.fills.trader.cash,
        c.record.sequence,
    );
    emit!(RouteExecuted {
        schema: VERSION,
        slot: now.slot,
        domain: *c.domain.address(),
        market: c.market.id,
        trader: c.record.financial,
        nonce: intent.nonce,
        explicit,
        buy: intent.buy,
        lots: intent.quantity,
        gross: selected.fills.totals.gross_atoms,
        fee: selected.fills.totals.fee_atoms,
        net: selected.fills.totals.all_in_atoms,
        risk_sequence: c.risk.sequence,
        risk_revision: c.budget.risk_revision,
        legs: pieces
    });
    Ok(())
}
#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct RouteLeg {
    pub maker: u32,
    pub position: Address,
    pub lots: u64,
    pub gross: u64,
    pub price_sequence: u64,
    pub depth_epoch: u64,
    pub structural_epoch: u64,
}
#[event]
pub struct RouteExecuted {
    pub schema: u8,
    pub slot: u64,
    pub domain: Address,
    pub market: u32,
    pub trader: Address,
    pub nonce: u64,
    pub explicit: bool,
    pub buy: bool,
    pub lots: u64,
    pub gross: u64,
    pub fee: u64,
    pub net: u64,
    pub risk_sequence: u64,
    pub risk_revision: u64,
    pub legs: Vec<RouteLeg>,
}
#[event]
pub struct FillApplied {
    pub schema: u8,
    pub market: u32,
    pub position: Address,
    pub sequence: u64,
    pub generation: u64,
    pub q: i64,
    pub basis: i128,
    pub checkpoint: i128,
    pub trading: i128,
    pub funding: i128,
    pub cash: u64,
}
fn emit_position(market: u32, position: Address, s: &Slot, cash: u64, sequence: u64) {
    emit!(FillApplied {
        schema: VERSION,
        market,
        position,
        sequence,
        generation: s.generation,
        q: s.q,
        basis: s.basis,
        checkpoint: s.checkpoint,
        trading: s.trading,
        funding: s.funding,
        cash
    });
}
