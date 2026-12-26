//! Atomic wallet-signed local execution. Compute the complete financial allocation before writing.
use super::*;
use rivalt_v03_core::{
    risk::Snapshot,
    routing::{
        Candidate, Execution, Fill, Limits, OrderGuard, OrderKind, Participant, Publication,
    },
    Position,
};
use ticks::Contribution;
mod accounts;
pub(crate) mod fee_counter;
use accounts::{key, Accounts};
mod membership;
#[cfg(feature = "local-unified")]
mod menu;
mod nominees;
#[cfg(feature = "local-unified")]
pub mod recovery;
#[cfg(feature = "local-recovery-shadow")]
pub(crate) mod shadow;
#[cfg(feature = "local-recovery")]
mod paused;
pub(crate) mod resume;
use membership::{apply_movements, Movement};
pub(crate) mod adl;
pub(crate) mod backstop;
pub(crate) mod collective;
pub(crate) mod cross_session;
pub(crate) mod insurance;
pub(crate) mod resting;
pub(crate) mod settlement;
pub(crate) mod takeover;
pub(crate) mod withdrawal;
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
fn contribution(p: Position, cash: u64, fraction: u64) -> Result<Contribution> {
    #[cfg(feature = "local-exact-lane-cash")]
    let result = Contribution::from_funded(
        p,
        rivalt_v03_core::risk::funded_units(cash.into(), fraction.into())
            .map_err(|_| Fault::Backing)?,
    );
    #[cfg(not(feature = "local-exact-lane-cash"))]
    let result = {
        require!(fraction == 0, Fault::Version);
        Contribution::isolated(p, cash.into())
    };
    result.map_err(|_| Fault::Arithmetic.into())
}
fn old_membership(
    a: &mut Accounts,
    layout: &RiskLayout,
    r: &ExecutionRecord,
    ip: &Isolated,
) -> Result<()> {
    require!(
        (r.indexed == 2) == ip.core.has_orders(),
        Fault::StaleMembership
    );
    let c = contribution(ip.core.financial()?, ip.cash, ip.fraction())?;
    if let Some(l) = r.checked_old(c, layout)? {
        let idx = a.page(layout.market, r.shard, l)?;
        ticks::verify_member(&a.views[idx], layout, r, l, c)?;
    }
    Ok(())
}
fn load_isolated(
    a: &mut Accounts,
    margin: Address,
    market: u32,
    layout: &RiskLayout,
    record: &ExecutionRecord,
) -> Result<(usize, Isolated)> {
    let idx = a.lookup(record.financial, true, Fault::StaleMembership)?;
    let ip: Isolated = a.read(idx)?;
    require!(
        ip.version == VERSION
            && ip.closed == 0
            && ip.margin == margin
            && ip.core.market == market
            && key(&[
                b"iso",
                margin.as_ref(),
                &market.to_le_bytes(),
                &ip.sub_id.to_le_bytes()
            ]) == record.financial,
        Fault::StaleMembership
    );
    old_membership(a, layout, record, &ip)?;
    Ok((idx, ip))
}
struct TradingAccounts<'a> {
    domain: &'a BorshAccount<Domain>,
    signing: &'a BorshAccount<OrderSigningDomain>,
    market: &'a BorshAccount<Market>,
    risk: &'a BorshAccount<MarketRiskEntry>,
    layout: &'a BorshAccount<RiskLayout>,
    margin: &'a BorshAccount<Margin>,
    record: &'a BorshAccount<ExecutionRecord>,
}
impl<'a> From<&'a ExecuteMarket> for TradingAccounts<'a> {
    fn from(c: &'a ExecuteMarket) -> Self {
        Self {
            domain: &c.domain,
            signing: &c.signing,
            market: &c.market,
            risk: &c.risk,
            layout: &c.layout,
            margin: &c.margin,
            record: &c.record,
        }
    }
}
struct Trader {
    isolated: Option<(usize, Isolated)>,
    rows: Vec<Row>,
    restricted_markets: Vec<u32>,
    base_limit: u64,
    funded_fraction: u64,
    slot: Slot,
    cash: u64,
    reserved: u64,
}
impl Trader {
    #[inline(never)]
    fn load(
        a: &mut Accounts,
        ctx: &TradingAccounts,
        snap: Snapshot,
        now: Publication,
    ) -> Result<Self> {
        let market = ctx.market.id;
        let mut restricted_markets = Vec::new();
        if ctx.risk.settlement_status != 0 {
            restricted_markets.push(market);
        }
        if ctx.margin.mode == 0 {
            let (idx, ip) =
                load_isolated(a, *ctx.margin.address(), market, &ctx.layout, &ctx.record)?;
            let rows = vec![(market, ip.core.financial()?, snap)];
            let slot = ip.core;
            return Ok(Self {
                rows,
                restricted_markets,
                slot,
                base_limit: rivalt_v03_core::MAX_LOTS as u64,
                funded_fraction: 0,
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
                let (snapshot, restricted) =
                    a.policy_snapshot(ctx.domain.id, *ctx.domain.address(), m, now)?;
                if restricted && !slot.clear() {
                    require!(
                        cfg!(feature = "local-restricted-reductions"),
                        Fault::DefaultRestricted
                    );
                    restricted_markets.push(m);
                }
                snapshot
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
            restricted_markets,
            rows,
            slot,
            base_limit: rivalt_v03_core::MAX_LOTS as u64,
            funded_fraction: 0,
            cash: ctx.margin.cash,
            reserved: ctx.margin.reserved,
        })
    }
    fn participant(&self, id: Address) -> Participant<'_> {
        Participant {
            id: id.to_bytes(),
            cash: self.cash,
            funded_fraction: self.funded_fraction,
            reserved: self.reserved,
            extra_risk_reservation: 0,
            base_limit: self.base_limit,
            restricted_markets: &self.restricted_markets,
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
    ctx: &TradingAccounts,
    signer: Address,
    intent: &RouteIntent,
    kind: OrderKind,
    trader: &Trader,
    now: Publication,
) -> Result<()> {
    require!(
        intent.schema == VERSION
            && intent.market == ctx.market.id
            && intent.expected_margin_sequence == ctx.margin.sequence
            && (signer == ctx.margin.owner
                || (signer == ctx.margin.delegate
                    && ctx.margin.delegate_flags & (if ctx.margin.kind == 1 { MAKER_UNWIND_DELEGATE } else { 1 })
                        != 0
                    && now.time < ctx.margin.delegate_expiry)),
        Fault::SignedOrder
    );
    let expected = rivalt_v03_core::routing::Domain {
        genesis: ctx.signing.genesis,
        clearing: ID.to_bytes(),
        collateral_domain: ctx.domain.address().to_bytes(),
        signature_version: ctx.signing.signature_version,
        kind,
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
    kind: OrderKind,
) -> Result<()> {
    // A forwarded signer alone does not authenticate this instruction's order bytes.
    require!(
        solana_instruction::syscalls::get_stack_height() == 1,
        Fault::SignedOrder
    );
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let signer = *ctx.accounts.signer.address();
    run_order(
        &mut a,
        &mut ctx.accounts,
        intent,
        kind,
        signer,
        None,
        None,
    )
}
pub(crate) fn execute_menu(
    ctx: &mut Context<ExecuteMarket>,
    intent: RouteIntent,
    menu: &AllocationMenu,
) -> Result<()> {
    require!(
        solana_instruction::syscalls::get_stack_height() == 1,
        Fault::SignedOrder
    );
    menu.validate(&intent)?;
    let signer = *ctx.accounts.signer.address();
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    run_order(
        &mut accounts,
        &mut ctx.accounts,
        intent,
        OrderKind::BestOfMenu,
        signer,
        None,
        Some(menu),
    )
}

#[inline(never)]
fn source_lane(a: &mut Accounts, c: &ExecuteMarket, trader: &mut Trader) -> Result<Address> {
    let id = c.margin.id.to_le_bytes();
    let mid = c.market.id.to_le_bytes();
    let reg_key = key(&[b"maker", &id]);
    let reg_index = a.lookup(reg_key, false, Fault::MakerBinding)?;
    let reg: MakerRegistration = a.read(reg_index)?;
    let lane_index = a.witness(
        key(&[b"maker_cap", &id, &mid, &0u16.to_le_bytes()]),
        Fault::MakerBinding,
    )?;
    let lane: MakerLane = a.read(lane_index)?;
    let (_, ip) = trader.isolated.as_ref().ok_or(Fault::MakerBinding)?;
    require!(
        reg.version == VERSION
            && reg.id == c.margin.id
            && reg.active == 1
            && reg.domain == *c.domain.address()
            && reg.margin == *c.margin.address()
            && reg.owner == c.margin.owner
            && lane.version == VERSION
            && lane.active == 1
            && lane.registration == reg_key
            && lane.market == c.market.id
            && lane.position == c.record.financial
            && ip.sub_id == 0
            && c.margin.mode == 0
            && c.margin.active_session() == 0,
        Fault::MakerBinding
    );
    trader.base_limit = lane
        .base_limit
        .checked_sub(lane.reserved_base)
        .ok_or(Fault::Obligation)?;
    trader.funded_fraction = ip.fraction();
    Ok(reg.producer)
}

fn run_order(
    a: &mut Accounts,
    c: &mut ExecuteMarket,
    intent: RouteIntent,
    kind: OrderKind,
    signer: Address,
    stored: Option<resting::LiveOrder>,
    menu: Option<&AllocationMenu>,
) -> Result<()> {
    let unwind = kind == OrderKind::MakerUnwind;
    let explicit = matches!(kind, OrderKind::Explicit | OrderKind::MakerUnwind);
    require!(c.margin.kind == u8::from(unwind), Fault::Inactive);
    let now = orders::now()?;
    require!(
        (1..=3).contains(&intent.candidates.len())
            && intent.candidates.windows(2).all(|x| x[0].id < x[1].id)
            && intent
                .candidates
                .iter()
                .all(|x| explicit || x.exact_lots == 0),
        Fault::SignedOrder
    );
    let snap = if cfg!(feature = "local-restricted-reductions") {
        c.risk.current_snapshot(now, c.market_state.revision)?
    } else {
        c.risk.ordinary_snapshot(now, c.market_state.revision)?
    };
    let book = TradingAccounts::from(&*c);
    let mut trader = Trader::load(a, &book, snap, now)?;
    let original_producer = if unwind {
        Some(source_lane(a, c, &mut trader)?)
    } else {
        None
    };
    if unwind || !trader.restricted_markets.is_empty() || c.margin.active_session() != 0 {
        let q = trader.slot.q;
        require!(
            q != 0 && intent.buy == (q < 0) && intent.quantity <= q.unsigned_abs(),
            Fault::DefaultRestricted
        );
    }
    guard(&book, signer, &intent, kind, &trader, now)?;
    if let Some(live) = &stored {
        live.check_trigger_and_position(&trader.slot, snap.price)?;
    }
    let mut nominees = Vec::with_capacity(intent.candidates.len());
    let mut cache = Vec::new();
    for candidate in &intent.candidates {
        require!(!unwind || candidate.id != c.margin.id, Fault::MakerBinding);
        let nominee = Nominee::load(a, c, candidate.id, snap, &mut cache)?;
        require!(
            original_producer != Some(nominee.registration.producer),
            Fault::MakerBinding
        );
        nominees.push(nominee);
    }
    match intent.candidates.len() {
        1 => apply::<1>(
            a,
            c,
            &intent,
            explicit,
            now,
            trader,
            &mut nominees,
            stored,
            menu,
        ),
        2 => apply::<2>(
            a,
            c,
            &intent,
            explicit,
            now,
            trader,
            &mut nominees,
            stored,
            menu,
        ),
        3 => apply::<3>(
            a,
            c,
            &intent,
            explicit,
            now,
            trader,
            &mut nominees,
            stored,
            menu,
        ),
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
    chunk: Option<rivalt_v03_core::intents::Chunk>,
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
    let maker_restrictions = if c.risk.settlement_status != 0 {
        core::slice::from_ref(&c.market.id)
    } else {
        &[]
    };
    let selected = selection::select_chunk(
        c.market.id,
        c.budget.maker_stress_bps,
        &limits,
        trader.participant(c.record.financial),
        core::array::from_fn(|i| nominees[i].participant(maker_restrictions)),
        core::array::from_fn(|i| nominees[i].offer(now, intent.buy)),
        chunk,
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
    stored: Option<resting::LiveOrder>,
    menu: Option<&AllocationMenu>,
) -> Result<()> {
    let chunk = stored.as_ref().map(|live| live.chunk);
    #[cfg(feature = "local-unified")]
    let mut sources: Vec<ExecutionSource> = nominees
        .iter()
        .map(|m| ExecutionSource {
            maker: m.registration.id,
            lane: m.lane.position,
            publication: m.lane.price,
            family: 0,
            generation: m.publication.0.structural_epoch,
            sequence: m.publication.1.sequence,
        })
        .collect();
    let selected = if let Some(menu) = menu {
        #[cfg(not(feature = "local-unified"))]
        return Err(Fault::Profile.into());
        #[cfg(feature = "local-unified")]
        menu::select::<N>(a, c, intent, now, &trader, nominees, menu, &mut sources)?
    } else {
        choose::<N>(c, intent, explicit, now, &trader, nominees, chunk)?
    };
    #[cfg(feature = "local-recovery-shadow")]
    let shadow = {
        let mut batch = shadow::Batch::new(&c.layout);
        batch.capture(a, c.record.financial, &trader.slot, trader.funded_fraction, trader.isolated.is_none())?;
        for (i, m) in nominees.iter().enumerate() {
            if selected.fills.makers[i].is_some() {
                batch.capture(a, m.record.financial, &m.position.core, m.position.fraction(), false)?;
            }
        }
        batch
    };
    let settled = if let Some(live) = stored {
        Some(live.book_fill(
            &mut trader,
            c,
            selected.fills.totals,
            selected.allocation.lots,
        )?)
    } else {
        None
    };
    let lots = selected.allocation.lots;
    let gross = selected.allocation.amounts;
    let mut moves = Vec::with_capacity(3);
    if let Some((_, ip)) = &trader.isolated {
        moves.push((
            N,
            Movement::for_order_state(
                a,
                &c.layout,
                &c.record,
                ip,
                selected.fills.trader.position,
                selected.fills.trader.cash,
                ip.fraction(),
                trader.slot.has_orders(),
            )?,
        ));
    }
    for (i, m) in nominees.iter().enumerate() {
        if let Some(f) = selected.fills.makers[i] {
            moves.push((
                i,
                Movement::plan(a, &c.layout, &m.record, &m.position, f.position, f.cash)?,
            ));
        }
    }
    let mut shards: Vec<u16> = nominees.iter().map(|n| n.record.shard).collect();
    if trader.isolated.is_some() {
        shards.push(c.record.shard);
    }
    a.validate_extra_pages(&c.layout, &shards)?;
    for (i, m) in nominees.iter().enumerate() {
        #[cfg(feature = "local-unified")]
        let canonical = sources[i].family == 0;
        #[cfg(not(feature = "local-unified"))]
        let canonical = true;
        if lots[i] != 0 && canonical {
            m.confirm(a, *c.market.address(), intent.buy, lots[i], gross[i])?;
        }
    }
    let locations = apply_movements(a, &c.layout, &moves)?;
    if trader.isolated.is_some() && chunk.is_some() {
        c.record.indexed = if trader.slot.has_orders() { 2 } else { 0 };
    }
    trader.commit(a, c, selected.fills.trader, locations[N])?;
    #[cfg(feature = "local-recovery-shadow")]
    shadow.commit(a, c.record.financial, &trader.slot, trader.funded_fraction, trader.isolated.is_none())?;
    if let Some((idx, order)) = settled {
        order.persist(a, idx, trader.reserved)?;
    }
    let mut pieces = Vec::with_capacity(N);
    for (i, m) in nominees.iter_mut().enumerate() {
        if let Some(f) = selected.fills.makers[i] {
            m.commit(a, f, intent.buy, lots[i], locations[i])?;
            #[cfg(feature = "local-recovery-shadow")]
            shadow.commit(a, m.record.financial, &m.position.core, m.position.fraction(), false)?;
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
            #[cfg(feature = "local-unified")]
            price_sequence: sources[i].sequence,
            #[cfg(not(feature = "local-unified"))]
            price_sequence: m.publication.1.sequence,
            depth_epoch: m.lane.depth_epoch,
            #[cfg(feature = "local-unified")]
            structural_epoch: sources[i].generation,
            #[cfg(not(feature = "local-unified"))]
            structural_epoch: m.publication.0.structural_epoch,
        });
    }
    #[cfg(feature = "local-unified")]
    c.fee_counter
        .credit(c.record.financial, selected.fills.totals.fee_atoms)?;
    #[cfg(not(feature = "local-unified"))]
    c.fees
        .accrue(&mut c.ledger, selected.fills.totals.fee_atoms)?;
    emit_position(
        c.market.id,
        c.record.financial,
        &trader.slot,
        selected.fills.trader.cash,
        c.record.sequence,
    );
    #[cfg(feature = "local-unified")]
    emit!(ExecutionAuthorization {
        schema: VERSION,
        trader: c.record.financial,
        nonce: intent.nonce,
        policy: if c.margin.kind == 1 {
            3
        } else if menu.is_some() {
            2
        } else if explicit {
            1
        } else {
            0
        },
        fee_counter: *c.fee_counter.address(),
        sources,
    });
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
