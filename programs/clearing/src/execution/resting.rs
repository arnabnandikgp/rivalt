//! Persistent trader instructions. A keeper supplies an order revision and an executable
//! quantity. The canonical order account supplies the economic terms and authority.
use super::*;
use anchor_lang::{AccountDeserialize, AnchorAccount};
mod page;
pub use page::*;
use rivalt_v03_core::{
    intents::{Chunk, Order, Placement, Status, Trigger},
    routing::RouteTotals,
    PRICE_QUANTUM,
};

#[derive(AnchorSerialize, AnchorDeserialize, IdlType, InitSpace, Clone, Copy, Default)]
pub struct RestingTerms {
    pub explicit: bool,
    pub partial: bool,
    pub reduce_only: bool,
    /// External price subatoms per lot. The signed all-in limit also applies.
    pub limit_price: u64,
    /// Zero is a limit; one triggers at or above, two at or below the mark.
    pub trigger: u8,
    pub trigger_price: u64,
}
impl RestingTerms {
    fn condition(&self) -> Result<Trigger> {
        let p = i128::from(self.trigger_price) * PRICE_QUANTUM;
        match self.trigger {
            0 if p == 0 => Ok(Trigger::Limit),
            1 | 2
                if p > 0 && i128::from(self.trigger_price) <= rivalt_v03_core::MAX_ORACLE_PRICE =>
            {
                Ok(if self.trigger == 1 {
                    Trigger::AtOrAbove(p)
                } else {
                    Trigger::AtOrBelow(p)
                })
            }
            _ => Err(Fault::SignedOrder.into()),
        }
    }
}

#[account(borsh)]
#[derive(InitSpace, Default)]
pub struct RestingOrder {
    pub version: u8,
    pub bump: u8,
    pub margin: Address,
    pub id: u64,
    pub financial: Address,
    pub signer: Address,
    pub genesis: [u8; 32],
    pub signature_version: u16,
    pub market: u32,
    pub buy: bool,
    pub terms: RestingTerms,
    pub all_in: u64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
    #[max_len(3)]
    pub candidates: Vec<SignedCandidate>,
    pub generation: u64,
    pub revision: u64,
    pub placed_lots: u64,
    pub placed_risk: u64,
    pub remaining: u64,
    pub risk: u64,
    pub fee_left: u64,
    /// 0 prepared, 1 open, 2 filled, 3 cancelled, 4 expired.
    pub status: u8,
}
impl RestingOrder {
    fn load(
        view: &AccountView,
        margin: Address,
        financial: Address,
        packed: Option<u64>,
        create: bool,
    ) -> Result<Self> {
        if let Some(id) = packed {
            return page::load(view, margin, financial, id, create);
        }
        let order = Self::individual(view)?;
        order.check_individual(view, margin)?;
        Ok(order)
    }
    fn individual(view: &AccountView) -> Result<Self> {
        require!(view.owner() == &ID && !view.executable(), Fault::Version);
        let bytes = view.try_borrow()?;
        require!(bytes.len() == 8 + Self::INIT_SPACE, Fault::Version);
        Self::try_deserialize(&mut &bytes[..]).map_err(|_| Fault::Version.into())
    }
    fn check_individual(&self, view: &AccountView, margin: Address) -> Result<()> {
        let (address, bump) =
            find_program_address(&[b"resting", margin.as_ref(), &self.id.to_le_bytes()], &ID);
        require!(
            self.margin == margin
                && self.version == VERSION
                && self.bump == bump
                && view.address() == &address,
            Fault::SignedOrder
        );
        Ok(())
    }
    // Both formats were authenticated on load. No CPI receives these writable accounts.
    fn store(&self, mut view: AccountView) -> Result<()> {
        require!(
            view.owner() == &ID && !view.executable() && view.is_writable(),
            Fault::Version
        );
        if view.data_len() != 8 + Self::INIT_SPACE {
            return page::write(view, self);
        }
        let mut bytes = view.try_borrow_mut()?;
        require!(bytes[..8] == *Self::DISCRIMINATOR, Fault::Version);
        <Self as SchemaWrite<anchor_lang::BorshConfig>>::write(&mut bytes[8..], self)
            .map_err(|_| Fault::Version.into())
    }
    fn active(&self) -> Result<Order> {
        require!(
            self.version == VERSION
                && self.status == 1
                && self.remaining > 0
                && self.remaining <= self.placed_lots
                && self.risk <= self.placed_risk,
            Fault::SignedOrder
        );
        Ok(Order {
            revision: self.revision,
            generation: self.generation,
            placed_lots: self.placed_lots,
            placed_risk_atoms: self.placed_risk,
            remaining: self.remaining,
            risk_atoms: self.risk,
            fee_left: self.fee_left,
            status: Status::Open,
        })
    }
    fn update(&mut self, plan: Order) {
        self.generation = plan.generation;
        self.revision = plan.revision;
        self.placed_lots = plan.placed_lots;
        self.placed_risk = plan.placed_risk_atoms;
        self.remaining = plan.remaining;
        self.risk = plan.risk_atoms;
        self.fee_left = plan.fee_left;
        self.status = match plan.status {
            Status::Open => 1,
            Status::Filled => 2,
            Status::Cancelled => 3,
            Status::Expired => 4,
        };
    }
    pub(super) fn persist(&self, a: &mut Accounts, idx: usize, reserved: u64) -> Result<()> {
        self.store(a.views[idx])?;
        self.signal(reserved);
        Ok(())
    }
    fn signal(&self, reserved: u64) {
        emit!(RestingOrderChanged {
            schema: VERSION,
            margin: self.margin,
            financial: self.financial,
            id: self.id,
            market: self.market,
            signer: self.signer,
            buy: self.buy,
            terms: self.terms,
            all_in: self.all_in,
            expiry_slot: self.expiry_slot,
            expiry_time: self.expiry_time,
            generation: self.generation,
            revision: self.revision,
            status: self.status,
            remaining: self.remaining,
            risk: self.risk,
            fee_left: self.fee_left,
            reserved
        });
    }
}
#[event]
pub struct RestingOrderChanged {
    pub schema: u8,
    pub margin: Address,
    pub financial: Address,
    pub id: u64,
    pub market: u32,
    pub signer: Address,
    pub buy: bool,
    pub terms: RestingTerms,
    pub all_in: u64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
    pub generation: u64,
    pub revision: u64,
    pub status: u8,
    pub remaining: u64,
    pub risk: u64,
    pub fee_left: u64,
    pub reserved: u64,
}

#[derive(Accounts)]
#[instruction(id:u64)]
pub struct InitializeRestingOrder {
    #[account(mut)]
    pub signer: Signer,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,constraint=margin.version==VERSION && margin.closed==0 && margin.kind==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=signer,space=8+RestingOrder::INIT_SPACE,seeds=[b"resting",margin.address().as_ref(),&id.to_le_bytes()],bump)]
    pub order: BorshAccount<RestingOrder>,
    pub system_program: Program<System>,
}
const TRADE: u8 = 1;
const CANCEL: u8 = 2;

fn authorized(margin: &Margin, signer: Address, time: i64, permission: u8) -> bool {
    signer == margin.owner
        || (signer == margin.delegate
            && margin.delegate_flags & permission != 0
            && time < margin.delegate_expiry)
}
fn top_level() -> Result<()> {
    require!(
        solana_instruction::syscalls::get_stack_height() == 1,
        Fault::SignedOrder
    );
    Ok(())
}
pub(crate) fn initialize(ctx: &mut Context<InitializeRestingOrder>, id: u64) -> Result<()> {
    top_level()?;
    let c = &mut ctx.accounts;
    require!(
        authorized(&c.margin, *c.signer.address(), orders::now()?.time, TRADE),
        Fault::Authority
    );
    require!(
        !cfg!(feature = "local-unified") || c.margin.mode == 1,
        Fault::Mode
    );
    c.order.version = VERSION;
    c.order.bump = ctx.bumps.order;
    c.order.id = id;
    c.order.margin = *c.margin.address();
    Ok(())
}

#[derive(Accounts)]
pub struct PlaceRestingOrder {
    pub signer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"sign",domain.address().as_ref()],bump=signing.bump,has_one=domain,constraint=signing.version==VERSION && signing.signature_version==rivalt_v03_core::routing::SIGNATURE_VERSION @ Fault::Domain)]
    pub signing: BorshAccount<OrderSigningDomain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,has_one=domain,constraint=risk.market_id==market.id @ Fault::Market)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.kind==0 && margin.closed==0 && margin.home_shard==0 && margin.mode<=1 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"exec",record.financial.as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.cross==margin.mode @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
    /// CHECK: RestingOrder::load authenticates owner, discriminator, PDA and logical row.
    #[account(mut)]
    pub order: UncheckedAccount,
}

fn change_slot(
    slot: &mut Slot,
    previous: u64,
    held: u64,
    opened: bool,
    closed: bool,
) -> Result<()> {
    slot.reservations = slot
        .reservations
        .checked_sub(previous)
        .and_then(|n| n.checked_add(held))
        .ok_or(Fault::Backing)?;
    slot.adjust_orders(opened, closed)
}
fn commit_reserve(
    a: &mut Accounts,
    layout: &RiskLayout,
    margin: &mut Margin,
    record: &mut ExecutionRecord,
    isolated: Option<(usize, Isolated)>,
    slot: Slot,
    reserved: u64,
) -> Result<()> {
    if let Some((idx, mut ip)) = isolated {
        require!(slot.reservations == reserved, Fault::Backing);
        let movement = Movement::for_order_state(
            a,
            layout,
            record,
            &ip,
            ip.core.financial()?,
            ip.cash,
            ip.fraction(),
            slot.has_orders(),
        )?;
        let locations = apply_movements(a, layout, &[(0, movement)])?;
        record.indexed = if slot.has_orders() { 2 } else { 0 };
        record.set_location(locations[0]);
        #[cfg(feature = "local-recovery-shadow")]
        shadow::track(
            a, layout, record.financial,
            (&ip.core, ip.fraction()), (&slot, ip.fraction()), false,
        )?;
        ip.core = slot;
        a.write(idx, &ip)?;
    } else {
        let index = margin.slots.binary_search_by_key(&slot.market, |s| s.market);
        #[cfg(feature = "local-recovery-shadow")]
        {
            let empty = Slot { market: slot.market, generation: 1, ..Slot::default() };
            let previous = index.map(|i| &margin.slots[i]).unwrap_or(&empty);
            shadow::track(a, layout, record.financial, (previous, 0), (&slot, 0), true)?;
        }
        match index {
            Ok(i) => margin.slots[i] = slot,
            Err(i) => {
                require!(margin.slots.len() < CAPACITY, Fault::Capacity);
                margin.slots.insert(i, slot);
            }
        }
        margin.reserved = reserved;
    }
    a.finish()?;
    advance(&mut record.sequence)?;
    advance(&mut margin.sequence)
}
pub(crate) fn place(
    ctx: &mut Context<PlaceRestingOrder>,
    terms: RestingTerms,
    route: RouteIntent,
    revision: u64,
    packed: Option<u64>,
) -> Result<()> {
    top_level()?;
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let margin = *c.margin.address();
    if let Some(id) = packed {
        require!(c.margin.mode == 0, Fault::Mode);
        if revision == 0 {
            page::check_creation(&mut a, margin, c.margin.sequence, id)?;
        }
    } else {
        require!(
            !cfg!(feature = "local-unified") || c.margin.mode == 1,
            Fault::Mode
        );
    }
    let mut stored = RestingOrder::load(
        c.order.account(),
        margin,
        c.record.financial,
        packed,
        revision == 0,
    )?;
    let now = orders::now()?;
    let signer = *c.signer.address();
    require!(
        c.margin.active_session() == 0 && stored.revision == revision,
        Fault::SignedOrder
    );
    let creating = stored.status == 0;
    require!(
        creating || (stored.financial == c.record.financial && stored.market == c.market.id),
        Fault::SignedOrder
    );
    terms.condition()?;
    require!(
        (1..=3).contains(&route.candidates.len())
            && route.candidates.windows(2).all(|w| w[0].id < w[1].id),
        Fault::SignedOrder
    );
    require!(
        route.candidates.iter().all(|x| x.authority_epoch > 0
            && x.control_epoch > 0
            && x.shape_epoch > 0
            && x.depth_epoch > 0),
        Fault::SignedOrder
    );
    let explicit_sum = route
        .candidates
        .iter()
        .try_fold(0u64, |a, x| a.checked_add(x.exact_lots))
        .ok_or(Fault::Arithmetic)?;
    require!(
        if terms.explicit {
            explicit_sum == route.quantity
                && route.candidates.iter().filter(|x| x.exact_lots > 0).count() <= 2
        } else {
            explicit_sum == 0
        },
        Fault::SignedOrder
    );
    let snap = c.risk.current_snapshot(now, c.market_state.revision)?;
    let book = TradingAccounts {
        domain: &c.domain,
        signing: &c.signing,
        market: &c.market,
        risk: &c.risk,
        layout: &c.layout,
        margin: &c.margin,
        record: &c.record,
    };
    let trader = Trader::load(&mut a, &book, snap, now)?;
    guard(
        &book,
        signer,
        &route,
        if terms.explicit {
            OrderKind::Explicit
        } else {
            OrderKind::Best
        },
        &trader,
        now,
    )?;
    #[cfg(feature = "local-durable-intents")]
    if creating && c.margin.mode == 0 {
        require!(
            trader.slot.open_orders < MAX_ISOLATED_ORDERS,
            Fault::Capacity
        );
    }
    let placement = Placement {
        market: route.market,
        signed_lots: i128::from(route.quantity) * if route.buy { 1 } else { -1 },
        limit_price: i128::from(terms.limit_price) * PRICE_QUANTUM,
        max_fee: route.max_fee,
        reduce_only: terms.reduce_only,
    };
    let participant = trader.participant(c.record.financial);
    let (previous, (next, total)) = if creating {
        (
            0,
            placement
                .reserve(participant, trader.slot.generation)
                .map_err(|_| Fault::Obligation)?,
        )
    } else {
        let old = stored.active()?;
        (
            old.held().map_err(|_| Fault::Arithmetic)?,
            old.replace(revision, trader.slot.generation, &placement, participant)
                .map_err(|_| Fault::Obligation)?,
        )
    };
    let mut slot = trader.slot;
    change_slot(
        &mut slot,
        previous,
        next.held().map_err(|_| Fault::Arithmetic)?,
        creating,
        false,
    )?;
    commit_reserve(
        &mut a,
        &c.layout,
        &mut c.margin,
        &mut c.record,
        trader.isolated,
        slot,
        total,
    )?;
    advance(&mut c.record.order_nonce)?;
    let o = &mut stored;
    o.financial = c.record.financial;
    o.market = route.market;
    o.signer = signer;
    o.genesis = route.genesis;
    o.signature_version = route.signature_version;
    o.buy = route.buy;
    o.terms = terms;
    o.all_in = route.all_in;
    o.expiry_slot = route.expiry_slot;
    o.expiry_time = route.expiry_time;
    o.candidates = route.candidates;
    o.update(next);
    o.store(*c.order.account())?;
    o.signal(total);
    Ok(())
}

#[derive(Accounts)]
pub struct CancelRestingOrder {
    pub signer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.kind==0 && margin.closed==0 && margin.home_shard==0 && margin.mode<=1 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"exec",record.financial.as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.cross==margin.mode @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
    /// CHECK: RestingOrder::load authenticates owner, discriminator, PDA and logical row.
    #[account(mut)]
    pub order: UncheckedAccount,
}

pub(crate) fn cancel(
    ctx: &mut Context<CancelRestingOrder>,
    revision: u64,
    packed: Option<u64>,
) -> Result<()> {
    top_level()?;
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    require!(packed.is_none() || c.margin.mode == 0, Fault::Mode);
    let mut o = RestingOrder::load(
        c.order.account(),
        *c.margin.address(),
        c.record.financial,
        packed,
        false,
    )?;
    require!(
        o.financial == c.record.financial && o.market == c.market.id,
        Fault::SignedOrder
    );
    let now = orders::now()?;
    let expired = now.slot >= o.expiry_slot || now.time >= o.expiry_time;
    let mut isolated = None;
    let (mut slot, total) = if c.margin.mode == 0 {
        let (idx, ip) = load_isolated(
            &mut a,
            *c.margin.address(),
            c.market.id,
            &c.layout,
            &c.record,
        )?;
        let slot = ip.core;
        isolated = Some((idx, ip));
        (slot, slot.reservations)
    } else {
        require!(
            c.record.financial == *c.margin.address() && c.record.indexed == 0,
            Fault::StaleMembership
        );
        let i = c
            .margin
            .slots
            .binary_search_by_key(&o.market, |s| s.market)
            .map_err(|_| Fault::IncompletePortfolio)?;
        (c.margin.slots[i], c.margin.reserved)
    };
    let old = o.active()?;
    if !authorized(&c.margin, *c.signer.address(), now.time, CANCEL) && !expired {
        // A keeper proves a current normal maintenance breach before cancelling a
        // live order. A cross session alone cannot authorize this after recovery.
        let cash = isolated
            .as_ref()
            .map(|(_, ip)| ip.cash)
            .unwrap_or(c.margin.cash);
        let slots = if isolated.is_some() {
            core::slice::from_ref(&slot)
        } else {
            require!(c.margin.active_session() != 0, Fault::Authority);
            c.margin.slots.as_slice()
        };
        let mut rows = Vec::with_capacity(slots.len());
        for leg in slots {
            let snap = a
                .policy_snapshot(c.domain.id, *c.domain.address(), leg.market, now)?
                .0;
            rows.push((leg.market, leg.financial()?, snap));
        }
        let health = rivalt_v03_core::risk::portfolio(cash.into(), total.into(), &rows)
            .map_err(|_| Fault::IncompletePortfolio)?;
        require!(
            health.surplus_bps <= 0 && (rows.iter().any(|row| row.1.q != 0) || health.equity < 0),
            Fault::Authority
        );
    }
    let (next, after) = old
        .cancel(revision, total, expired)
        .map_err(|_| Fault::SignedOrder)?;
    change_slot(
        &mut slot,
        old.held().map_err(|_| Fault::Arithmetic)?,
        0,
        false,
        true,
    )?;
    commit_reserve(
        &mut a,
        &c.layout,
        &mut c.margin,
        &mut c.record,
        isolated,
        slot,
        after,
    )?;
    o.update(next);
    o.store(*c.order.account())?;
    o.signal(after);
    Ok(())
}

pub(super) const MAX_ISOLATED_ORDERS: u32 = if cfg!(feature = "local-unified") {
    page::CAP
} else {
    16
};

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct CancelledAdlOrder {
    pub id: u64,
    pub revision: u64,
    pub released: u64,
}

#[event]
pub struct AdlOrdersReleased {
    pub schema: u8,
    pub margin: Address,
    pub financial: Address,
    pub market: u32,
    pub reserved_after: u64,
    pub orders: Vec<CancelledAdlOrder>,
}

pub(super) struct AdlOrderChanges {
    writes: Vec<(usize, RestingOrder, CancelledAdlOrder)>,
}

impl AdlOrderChanges {
    #[inline(never)]
    pub(super) fn commit(
        self,
        accounts: &mut Accounts,
        margin: Address,
        financial: Address,
        slot: &Slot,
    ) -> Result<()> {
        if self.writes.is_empty() {
            return Ok(());
        }
        let mut orders = Vec::with_capacity(self.writes.len());
        for (index, order, receipt) in self.writes {
            order.store(accounts.views[index])?;
            orders.push(receipt);
        }
        emit!(AdlOrdersReleased {
            schema: VERSION,
            margin,
            financial,
            market: slot.market,
            reserved_after: slot.reservations,
            orders
        });
        Ok(())
    }
}

/// The complete live-order set is proved by the slot count and reservation sum.
#[inline(never)]
pub(super) fn plan_adl_orders(
    accounts: &mut Accounts,
    margin: Address,
    financial: Address,
    slot: Slot,
    exhausts_collateral: bool,
) -> Result<(Slot, AdlOrderChanges)> {
    if !slot.has_orders() {
        require!(slot.reservations == 0, Fault::Obligation);
        return Ok((slot, AdlOrderChanges { writes: Vec::new() }));
    }
    let mut unseen = slot;
    let mut after = slot;
    require!(slot.order_count() <= MAX_ISOLATED_ORDERS, Fault::Capacity);
    let mut changes = Vec::with_capacity(slot.order_count() as usize);
    for index in 0..accounts.views.len() {
        let view = accounts.views[index];
        if view.owner() != &ID || view.executable() {
            continue;
        }
        let key = *view.address();
        let mut visit = |mut order: RestingOrder| -> Result<()> {
            let old = order.active()?;
            require!(
                order.market == slot.market
                    && order.generation != 0
                    && order.generation <= slot.generation,
                Fault::SignedOrder
            );
            let held = old.held().map_err(|_| Fault::Arithmetic)?;
            change_slot(&mut unseen, held, 0, false, true)?;
            if !exhausts_collateral && order.generation < slot.generation {
                accounts.witness(key, Fault::Obligation)?;
                return Ok(());
            }
            accounts.lookup(key, true, Fault::Obligation)?;
            let (next, reserved) = old
                .cancel(order.revision, after.reservations, false)
                .map_err(|_| Fault::SignedOrder)?;
            change_slot(&mut after, held, 0, false, true)?;
            order.update(next);
            require!(reserved == after.reservations, Fault::Backing);
            let receipt = CancelledAdlOrder {
                id: order.id,
                revision: next.revision,
                released: held,
            };
            changes.push((index, order, receipt));
            Ok(())
        };
        if cfg!(feature = "local-unified")
            && view.try_borrow()?.starts_with(OrderPage::DISCRIMINATOR)
        {
            let h = page::header(&view)?;
            if h.margin == margin && h.financial == financial {
                for row in page::slots(h.active) {
                    visit(page::read(&view, &h, row)?.ok_or(Fault::Obligation)?)?;
                }
            }
        } else if view.try_borrow()?.starts_with(RestingOrder::DISCRIMINATOR) {
            let o = RestingOrder::individual(&view)?;
            if o.margin == margin && o.financial == financial {
                o.check_individual(&view, margin)?;
                visit(o)?;
            }
        }
    }
    require!(
        !unseen.has_orders() && unseen.reservations == 0,
        Fault::Obligation
    );
    Ok((after, AdlOrderChanges { writes: changes }))
}

pub(super) struct LiveOrder {
    index: usize,
    stored: RestingOrder,
    pub(super) chunk: Chunk,
}
impl LiveOrder {
    pub(super) fn check_trigger_and_position(&self, slot: &Slot, mark: i128) -> Result<()> {
        require!(
            self.stored
                .terms
                .condition()?
                .reached(mark)
                .map_err(|_| Fault::SignedOrder)?,
            Fault::SignedOrder
        );
        if self.stored.terms.reduce_only {
            require!(
                slot.q != 0
                    && self.stored.buy == (slot.q < 0)
                    && self.chunk.lots <= slot.q.unsigned_abs(),
                Fault::SignedOrder
            );
        }
        Ok(())
    }
    pub(super) fn book_fill(
        mut self,
        trader: &mut Trader,
        c: &mut ExecuteMarket,
        totals: RouteTotals,
        lots: [u64; 3],
    ) -> Result<(usize, RestingOrder)> {
        let (next, total) = self
            .chunk
            .settlement(totals.gross_atoms, totals.fee_atoms, trader.reserved)
            .map_err(|_| Fault::SignedOrder)?;
        change_slot(
            &mut trader.slot,
            self.chunk.order.held().map_err(|_| Fault::Arithmetic)?,
            next.held().map_err(|_| Fault::Arithmetic)?,
            false,
            next.status == Status::Filled,
        )?;
        if trader.isolated.is_none() {
            c.margin.reserved = total;
        }
        trader.reserved = total;
        if self.stored.terms.explicit {
            for (candidate, filled) in self.stored.candidates.iter_mut().zip(lots) {
                candidate.exact_lots = candidate
                    .exact_lots
                    .checked_sub(filled)
                    .ok_or(Fault::SignedOrder)?;
            }
        }
        self.stored.update(next);
        Ok((self.index, self.stored))
    }
}
pub(crate) fn execute(
    ctx: &mut Context<ExecuteMarket>,
    id: u64,
    revision: u64,
    lots: u64,
    exact: Vec<u64>,
    packed: bool,
) -> Result<()> {
    top_level()?;
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let address = if packed {
        require!(c.margin.mode == 0, Fault::Mode);
        page::address(*c.margin.address(), c.record.financial, id)?
    } else {
        key(&[b"resting", c.margin.address().as_ref(), &id.to_le_bytes()])
    };
    let index = a.lookup(address, true, Fault::SignedOrder)?;
    let stored = RestingOrder::load(
        &a.views[index],
        *c.margin.address(),
        c.record.financial,
        packed.then_some(id),
        false,
    )?;
    require!(
        stored.margin == *c.margin.address()
            && stored.financial == c.record.financial
            && stored.id == id
            && stored.market == c.market.id
            && stored.revision == revision,
        Fault::SignedOrder
    );
    let order = stored.active()?;
    require!(
        lots > 0 && lots <= order.remaining && (stored.terms.partial || lots == order.remaining),
        Fault::SignedOrder
    );
    let mut candidates = stored.candidates.clone();
    let explicit = stored.terms.explicit;
    if explicit {
        require!(exact.len() == candidates.len(), Fault::SignedOrder);
        let mut sum = 0u64;
        for (candidate, part) in candidates.iter_mut().zip(exact) {
            require!(part <= candidate.exact_lots, Fault::SignedOrder);
            sum = sum.checked_add(part).ok_or(Fault::Arithmetic)?;
            candidate.exact_lots = part;
        }
        require!(sum == lots, Fault::SignedOrder);
    } else {
        require!(exact.is_empty(), Fault::SignedOrder);
    }
    let cap = u128::from(stored.all_in) * u128::from(lots);
    let size = u128::from(stored.placed_lots);
    let all_in = u64::try_from(if stored.buy {
        cap / size
    } else {
        cap.div_ceil(size)
    })
    .map_err(|_| Fault::Arithmetic)?;
    let signer = stored.signer;
    let route = RouteIntent {
        genesis: stored.genesis,
        schema: stored.version,
        signature_version: stored.signature_version,
        market: stored.market,
        buy: stored.buy,
        quantity: lots,
        all_in,
        max_fee: stored.fee_left,
        expected_margin_sequence: c.margin.sequence,
        expected_sequence: c.record.sequence,
        expected_generation: order.generation,
        nonce: c.record.order_nonce,
        expiry_slot: stored.expiry_slot,
        expiry_time: stored.expiry_time,
        candidates,
    };
    let chunk = Chunk {
        order,
        revision,
        generation: order.generation,
        lots,
        partial: stored.terms.partial,
        buy: stored.buy,
        gross_price_subatoms: stored.terms.limit_price,
    };
    run_order(
        &mut a,
        c,
        route,
        if explicit {
            OrderKind::Explicit
        } else {
            OrderKind::Best
        },
        signer,
        Some(LiveOrder {
            index,
            stored,
            chunk,
        }),
        None,
    )
}
