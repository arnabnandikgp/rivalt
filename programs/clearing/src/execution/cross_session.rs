//! Bounded, permissionless cross liquidation over authenticated current portfolio inputs.
use super::*;
use rivalt_v03_core::{
    cross_liquidation::{self, Evaluation},
    default::MarketPolicy,
    settlement::collect_portfolio,
    takeover::Receiver,
};

#[account(borsh)]
#[derive(InitSpace)]
pub struct PortfolioLiquidation {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub margin: Address,
    pub id: u64,
    pub started_slot: u64,
    pub step: u64,
    pub completed: bool,
    #[max_len(16)]
    pub held_markets: Vec<u32>,
}

#[derive(Accounts)]
#[instruction(session_id:u64)]
pub struct BeginCrossLiquidation {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==1 && margin.kind==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=payer,space=8+PortfolioLiquidation::INIT_SPACE,seeds=[b"liq_session",margin.address().as_ref(),&session_id.to_le_bytes()],bump)]
    pub session: Box<BorshAccount<PortfolioLiquidation>>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct ManageCrossLiquidation {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==1 && margin.kind==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"liq_session",margin.address().as_ref(),&session.id.to_le_bytes()],bump=session.bump,has_one=domain,has_one=margin,constraint=session.version==VERSION && session.completed==false && margin.active_session()==session.id && session.id!=0 @ Fault::LiquidationSession)]
    pub session: Box<BorshAccount<PortfolioLiquidation>>,
}

#[derive(Accounts)]
pub struct TakeCrossLeg {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==1 && margin.kind==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"liq_session",margin.address().as_ref(),&session.id.to_le_bytes()],bump=session.bump,has_one=domain,has_one=margin,constraint=session.version==VERSION && session.completed==false && margin.active_session()==session.id && session.id!=0 @ Fault::LiquidationSession)]
    pub session: Box<BorshAccount<PortfolioLiquidation>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"margin",receiver.owner.as_ref(),&receiver.id.to_le_bytes()],bump=receiver.bump,has_one=domain,constraint=receiver.version==VERSION && receiver.kind==backstop::BACKSTOP && receiver.mode==0 && receiver.closed==0 && receiver.home_shard==0 @ Fault::Mode)]
    pub receiver: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",receiver.address().as_ref(),&market.id.to_le_bytes(),&receiver_position.sub_id.to_le_bytes()],bump=receiver_position.bump,constraint=receiver_position.margin==*receiver.address(),constraint=receiver_position.version==VERSION && receiver_position.closed==0 && receiver_position.core.market==market.id @ Fault::Inactive)]
    pub receiver_position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",receiver_position.address().as_ref()],bump=receiver_record.bump,has_one=domain,constraint=receiver_record.version==VERSION && receiver_record.financial==*receiver_position.address() @ Fault::StaleMembership)]
    pub receiver_record: Box<BorshAccount<ExecutionRecord>>,
    #[account(seeds=[b"backstop_cap",receiver.address().as_ref(),&market.id.to_le_bytes()],bump=capacity.bump,
        constraint=capacity.version==VERSION && capacity.active==1 && capacity.market==market.id && capacity.margin==*receiver.address() && capacity.position==*receiver_position.address() @ Fault::Inactive)]
    pub capacity: Box<BorshAccount<BackstopCapacity>>,
}

#[derive(Accounts)]
pub struct CollectCrossDebt {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==1 && margin.kind==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"liq_session",margin.address().as_ref(),&session.id.to_le_bytes()],bump=session.bump,has_one=domain,has_one=margin,constraint=session.version==VERSION && session.completed==false && margin.active_session()==session.id && session.id!=0 @ Fault::LiquidationSession)]
    pub session: Box<BorshAccount<PortfolioLiquidation>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
}

#[event]
pub struct CrossSessionChanged {
    pub schema: u8,
    pub margin: Address,
    pub session_id: u64,
    pub step: u64,
    pub margin_sequence: u64,
    pub completed: bool,
    pub normal_surplus_bps: i128,
    pub conservative_surplus_bps: i128,
}

#[event]
pub struct CrossPayoutGateChanged {
    pub schema: u8,
    pub margin: Address,
    pub session_id: u64,
    pub market: u32,
    pub added: bool,
    pub debt_units: i128,
    pub status: u8,
    pub default_epoch: u64,
    pub policy_revision: u64,
    pub risk_sequence: u64,
}

#[event]
pub struct CrossLegTaken {
    pub schema: u8,
    pub margin: Address,
    pub session_id: u64,
    pub step: u64,
    pub market: u32,
    pub receiver: Address,
    pub lots: i64,
    pub price: i128,
    pub funding_index: i128,
    pub previous_surplus_bps: i128,
    pub source_quantity: i64,
    pub receiver_quantity: i64,
}

#[event]
pub struct CrossDebtCollected {
    pub schema: u8,
    pub margin: Address,
    pub session_id: u64,
    pub step: u64,
    pub market: u32,
    pub cash: u64,
    pub atoms: u64,
    pub pool_credit: i128,
    pub dust_credit: i128,
    pub remaining_debt: i128,
    pub ledger_sequence: u64,
}

// Read every slot from the canonical packed account. The financial core verifies ordering,
// uniqueness, arithmetic bounds and full-policy alignment before authorization.
struct Portfolio {
    rows: Vec<Row>,
    policies: Vec<MarketPolicy>,
    evaluation: Evaluation,
}

impl Portfolio {
    fn read(
        a: &mut Accounts,
        domain: &BorshAccount<Domain>,
        m: &Margin,
        limit: i128,
    ) -> Result<Self> {
        require!(
            m.slots.len() <= CAPACITY
                && m.slots
                    .iter()
                    .try_fold(0u64, |sum, s| sum.checked_add(s.reservations))
                    == Some(m.reserved)
                && (cfg!(feature = "local-durable-intents") || m.reserved == 0),
            Fault::Obligation
        );
        let now = orders::now()?;
        let mut rows = Vec::with_capacity(m.slots.len());
        let mut policies = Vec::with_capacity(m.slots.len());
        for slot in &m.slots {
            let (snapshot, policy) =
                a.cross_policy_input(domain.id, *domain.address(), slot.market, now)?;
            rows.push((slot.market, slot.financial()?, snapshot));
            policies.push(policy);
        }
        let evaluation =
            cross_liquidation::evaluate(m.cash.into(), m.reserved.into(), &rows, &policies, limit)
                .map_err(|_| Fault::IncompletePortfolio)?;
        Ok(Self {
            rows,
            policies,
            evaluation,
        })
    }
    fn debt(row: &Row) -> Result<i128> {
        let (_, p, s) = *row;
        let prepared = p.prepare(s.price, s.index).map_err(|_| Fault::Arithmetic)?;
        Ok((-(prepared.trading + prepared.funding)).max(0))
    }
    fn require_recorded(&self, s: &PortfolioLiquidation) -> Result<()> {
        if self.evaluation.health.normal.equity < 0 {
            for row in &self.rows {
                require!(
                    Self::debt(row)? == 0 || s.held_markets.contains(&row.0),
                    Fault::CrossDefaultRequired
                );
            }
        }
        Ok(())
    }
    fn register_debts(
        &self,
        accounts: &mut Accounts,
        domain: &BorshAccount<Domain>,
        s: &mut PortfolioLiquidation,
    ) -> Result<()> {
        require!(
            self.evaluation.health.normal.equity < 0,
            Fault::NoVerifiedDeficit
        );
        let previous = s.held_markets.len();
        for row in &self.rows {
            let debt = Self::debt(row)?;
            if debt > 0 && !s.held_markets.contains(&row.0) {
                change_hold(accounts, domain, s, row.0, debt, true)?;
            }
        }
        require!(s.held_markets.len() > previous, Fault::NoVerifiedDeficit);
        Ok(())
    }
}

fn change_hold(
    a: &mut Accounts,
    domain: &BorshAccount<Domain>,
    s: &mut PortfolioLiquidation,
    market: u32,
    debt: i128,
    add: bool,
) -> Result<()> {
    let ri = a.lookup(
        key(&[
            b"risk_snap",
            &domain.id.to_le_bytes(),
            &market.to_le_bytes(),
        ]),
        true,
        Fault::IncompletePortfolio,
    )?;
    let mut risk: MarketRiskEntry = a.read(ri)?;
    // Portfolio::read already authenticated this exact account and its live P/F.
    risk.change_cross_hold(add)?;
    match (s.held_markets.binary_search(&market), add) {
        (Err(i), true) if s.held_markets.len() < CAPACITY => s.held_markets.insert(i, market),
        (Ok(i), false) => {
            s.held_markets.remove(i);
        }
        _ => return Err(Fault::LiquidationSession.into()),
    }
    a.write(ri, &risk)?;
    emit!(CrossPayoutGateChanged {
        schema: VERSION,
        margin: s.margin,
        session_id: s.id,
        market,
        added: add,
        debt_units: debt,
        status: risk.settlement_status,
        default_epoch: risk.default_epoch,
        policy_revision: risk.risk_policy_version,
        risk_sequence: risk.sequence
    });
    Ok(())
}

fn guard(m: &Margin, s: &PortfolioLiquidation, step: u64, sequence: u64) -> Result<()> {
    require!(
        s.step == step && m.sequence == sequence,
        Fault::LiquidationSession
    );
    Ok(())
}

fn signal(s: &PortfolioLiquidation, m: &Margin, normal: i128, conservative: i128) {
    emit!(CrossSessionChanged {
        schema: VERSION,
        margin: s.margin,
        session_id: s.id,
        step: s.step,
        margin_sequence: m.sequence,
        completed: s.completed,
        normal_surplus_bps: normal,
        conservative_surplus_bps: conservative
    });
}

pub(crate) fn begin(ctx: &mut Context<BeginCrossLiquidation>, id: u64) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    require!(
        c.margin.active_session() == 0 && id != 0 && c.margin.sequence.checked_add(1) == Some(id),
        Fault::LiquidationSession
    );
    let view = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?;
    let h = view.evaluation.health;
    require!(
        h.normal.surplus_bps <= 0 && (h.normal.equity < 0 || view.rows.iter().any(|r| r.1.q != 0)),
        Fault::NotLiquidatable
    );
    let s = &mut c.session;
    s.version = VERSION;
    s.bump = ctx.bumps.session;
    s.domain = *c.domain.address();
    s.margin = *c.margin.address();
    s.id = id;
    s.started_slot = orders::now()?.slot;
    c.margin.set_session(id)?;
    advance(&mut c.margin.sequence)?;
    if h.normal.equity < 0 {
        view.register_debts(&mut a, &c.domain, s)?;
    }
    a.finish()?;
    // A newly restricted market can revalue other positive claims; emit post-commit valuation.
    let post = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?
        .evaluation
        .health;
    signal(
        s,
        &c.margin,
        post.normal.surplus_bps,
        post.conservative_surplus_bps,
    );
    Ok(())
}

pub(crate) fn record_debtor_markets(
    ctx: &mut Context<ManageCrossLiquidation>,
    step: u64,
    sequence: u64,
) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    guard(&c.margin, &c.session, step, sequence)?;
    let view = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?;
    view.register_debts(&mut a, &c.domain, &mut c.session)?;
    a.finish()?;
    advance(&mut c.session.step)?;
    advance(&mut c.margin.sequence)?;
    let h = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?
        .evaluation
        .health;
    signal(
        &c.session,
        &c.margin,
        h.normal.surplus_bps,
        h.conservative_surplus_bps,
    );
    Ok(())
}

pub(crate) fn finish(
    ctx: &mut Context<ManageCrossLiquidation>,
    step: u64,
    sequence: u64,
) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    guard(&c.margin, &c.session, step, sequence)?;
    let view = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?;
    let h = view.evaluation.health;
    require!(c.session.held_markets.is_empty(), Fault::DefaultRestricted);
    let flat = view.rows.iter().all(|r| r.1.q == 0);
    if flat {
        for row in &view.rows {
            require!(Portfolio::debt(row)? == 0, Fault::Obligation);
        }
    } else {
        require!(h.normal.surplus_bps > 0, Fault::NotLiquidatable);
    }
    a.finish()?;
    c.margin.set_session(0)?;
    c.session.completed = true;
    advance(&mut c.margin.sequence)?;
    advance(&mut c.session.step)?;
    signal(
        &c.session,
        &c.margin,
        h.normal.surplus_bps,
        h.conservative_surplus_bps,
    );
    Ok(())
}

pub(crate) fn take(
    ctx: &mut Context<TakeCrossLeg>,
    step: u64,
    sequence: u64,
    receiver_sequence: u64,
    max_lots: u64,
) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    guard(&c.margin, &c.session, step, sequence)?;
    require!(
        c.receiver_record.sequence == receiver_sequence && c.receiver_record.cross == 0,
        Fault::StaleMembership
    );
    require!(
        c.capacity
            .notice()?
            .accepts_new_takeover(orders::now()?.time),
        Fault::BackstopNotice
    );
    require!(
        c.margin.slots.iter().all(|s| !s.has_orders()),
        Fault::Obligation
    );
    let view = Portfolio::read(&mut a, &c.domain, &c.margin, max_lots.into())?;
    view.require_recorded(&c.session)?;
    let i = view
        .rows
        .binary_search_by_key(&c.market.id, |r| r.0)
        .map_err(|_| Fault::IncompletePortfolio)?;
    let snapshot = view.rows[i].2;
    let ip = &mut c.receiver_position;
    let transfer = cross_liquidation::take(
        c.margin.cash.into(),
        c.margin.reserved.into(),
        &view.rows,
        &view.policies,
        c.market.id,
        max_lots.into(),
        Receiver {
            position: ip.core.financial()?,
            committed_cash: ip.cash.into(),
            reserved_cash: ip.core.reservations.into(),
            max_base: c.capacity.max_abs_base.into(),
            reserved_base: c.capacity.reserved_base.into(),
            stress_atoms: c.capacity.stress_atoms.into(),
        },
        ip.fraction().into(),
    )
    .map_err(|_| Fault::NotLiquidatable)?;
    let movement = Movement::plan(
        &mut a,
        &c.layout,
        &c.receiver_record,
        ip,
        transfer.receiver_after,
        ip.cash,
    )?;
    #[cfg(feature = "local-recovery-shadow")]
    let batch = {
        let mut batch = shadow::Batch::new(&c.layout);
        batch.capture_position(&mut a, ip)?;
        batch.capture(&mut a, *c.margin.address(), &c.margin.slots[i], 0, true)?;
        batch
    };
    a.finish()?;
    let locations = apply_movements(&mut a, &c.layout, &[(0, movement)])?;
    c.receiver_record.set_location(locations[0]);
    ip.core.apply(transfer.receiver_after)?;
    c.margin.slots[i].apply(transfer.source_after)?;
    #[cfg(feature = "local-recovery-shadow")]
    {
        batch.commit_position(&mut a, ip)?;
        batch.commit(&mut a, *c.margin.address(), &c.margin.slots[i], 0, true)?;
    }
    advance(&mut c.receiver_record.sequence)?;
    advance(&mut c.receiver_record.order_nonce)?;
    advance(&mut c.receiver.sequence)?;
    advance(&mut c.margin.sequence)?;
    advance(&mut c.session.step)?;
    emit!(CrossLegTaken {
        schema: VERSION,
        margin: c.session.margin,
        session_id: c.session.id,
        step: c.session.step,
        market: c.market.id,
        receiver: *ip.address(),
        lots: i64::try_from(transfer.lots).map_err(|_| Fault::Arithmetic)?,
        price: snapshot.price,
        funding_index: snapshot.index,
        previous_surplus_bps: transfer.previous.normal.surplus_bps,
        source_quantity: c.margin.slots[i].q,
        receiver_quantity: ip.core.q
    });
    signal(
        &c.session,
        &c.margin,
        transfer.next_normal_surplus_bps,
        transfer.next_conservative_surplus_bps,
    );
    Ok(())
}

pub(crate) fn collect(
    ctx: &mut Context<CollectCrossDebt>,
    step: u64,
    sequence: u64,
    market: u32,
) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    guard(&c.margin, &c.session, step, sequence)?;
    let view = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?;
    view.require_recorded(&c.session)?;
    require!(
        c.margin.slots.iter().all(|s| !s.has_orders()),
        Fault::Obligation
    );
    let (cash_after, plan) =
        collect_portfolio(c.margin.cash.into(), c.margin.reserved.into(), &view.rows)
            .map_err(|_| Fault::Obligation)?;
    if cash_after != i128::from(c.margin.cash) {
        advance(&mut c.ledger.sequence)?;
    }
    advance(&mut c.session.step)?;
    let mut started = false;
    for (i, row) in plan.iter().enumerate() {
        let remaining = (-(row.position.trading + row.position.funding)).max(0);
        let release = remaining == 0 && c.session.held_markets.contains(&row.market);
        if !release && row.pool_subatoms == 0 && row.position == view.rows[i].1 {
            continue;
        }
        if !started {
            require!(market == row.market, Fault::Obligation);
            started = true;
        }
        let atoms = u64::try_from(row.atoms).map_err(|_| Fault::Arithmetic)?;
        if row.pool_subatoms > 0 {
            withdrawal::credit_collection(&mut a, &mut c.ledger, row)?;
        }
        c.margin.cash = c.margin.cash.checked_sub(atoms).ok_or(Fault::Backing)?;
        #[cfg(feature = "local-recovery-shadow")]
        let previous = c.margin.slots[i];
        c.margin.slots[i].apply(row.position)?;
        #[cfg(feature = "local-recovery-shadow")]
        shadow::cross(
            &mut a, *c.domain.address(), *c.margin.address(), None, &previous, &c.margin.slots[i],
        )?;
        if release {
            change_hold(&mut a, &c.domain, &mut c.session, row.market, 0, false)?;
        }
        emit!(CrossDebtCollected {
            schema: VERSION,
            margin: c.session.margin,
            session_id: c.session.id,
            step: c.session.step,
            market: row.market,
            cash: c.margin.cash,
            atoms,
            pool_credit: row.pool_subatoms,
            dust_credit: row.dust_subatoms,
            remaining_debt: remaining,
            ledger_sequence: c.ledger.sequence
        });
    }
    require!(started, Fault::Obligation);
    a.finish()?;
    advance(&mut c.margin.sequence)?;
    let post = Portfolio::read(&mut a, &c.domain, &c.margin, 1)?;
    post.require_recorded(&c.session)?;
    let h = post.evaluation.health;
    signal(
        &c.session,
        &c.margin,
        h.normal.surplus_bps,
        h.conservative_surplus_bps,
    );
    Ok(())
}
