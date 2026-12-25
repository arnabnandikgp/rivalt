//! A scoped, revocable emergency authorization tied to a verified unresolved default.
//! This instruction never writes trading, settlement or custody accounts.
use super::*;
use anchor_spl::token::TokenAccount;
use rivalt_v03_core::{
    adl::full_pair,
    resolution::{DrawBudget, InsuranceBalances},
    takeover::Receiver,
    SCALE,
};

pub(super) const GUARDIAN: u8 = 2;

#[account(borsh)]
#[derive(InitSpace)]
pub struct AdlAuthorization {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: u32,
    pub evidence: Address,
    pub guardian_role: Address,
    pub named_backstop: Option<Address>,
    pub keeper: Address,
    pub nonce: u64,
    pub expires_at: i64,
    pub generation: u64,
    pub policy_revision: u64,
    pub used: u8,
}

#[derive(Accounts)]
#[instruction(nonce:u64)]
pub struct AuthorizeAdl {
    #[account(mut)]
    pub guardian: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[GUARDIAN],guardian.address().as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION && role.tag==GUARDIAN && role.market==market.id && role.key==*guardian.address() && role.enabled==1 @ Fault::Authority)]
    pub role: Box<BorshAccount<Role>>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,
        constraint=risk.version==VERSION && risk.market_id==market.id && risk.settlement_status==1 @ Fault::DefaultRestricted)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&risk.default_epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==risk.default_epoch && evidence.policy_revision==risk.risk_policy_version @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,
        constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,address=evidence.position @ Fault::DefaultEpoch,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,
        constraint=record.version==VERSION && record.financial==*position.address() && record.market==market.id && record.cross==0 @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
    #[account(init,payer=guardian,space=8+AdlAuthorization::INIT_SPACE,seeds=[b"adl_auth",evidence.address().as_ref(),role.address().as_ref(),&nonce.to_le_bytes()],bump)]
    pub authorization: Box<BorshAccount<AdlAuthorization>>,
    pub system_program: Program<System>,
}

#[event]
pub struct AdlAuthorized {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub evidence: Address,
    pub authorization: Address,
    pub guardian: Address,
    pub keeper: Address,
    pub expires_at: i64,
    /// Digest of the keeper's retained report on insurance and ordinary receiver capacity.
    pub report_digest: [u8; 32],
    pub named_backstop: Option<Address>,
    pub observed_deficit: i128,
}

pub(crate) fn authorize(
    ctx: &mut Context<AuthorizeAdl>,
    nonce: u64,
    keeper: Address,
    expires_at: i64,
    report_digest: [u8; 32],
    named_backstop: Option<Address>,
) -> Result<()> {
    let mut pages = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    require!(
        keeper != Address::default()
            && report_digest != [0; 32]
            && now.time < expires_at
            && expires_at <= a.role.expiry,
        Fault::Authority
    );
    require!(
        a.evidence.q != 0
            && a.evidence.deficit > 0
            && a.position.core.generation == a.evidence.generation
            && a.position.core.q != 0,
        Fault::DefaultEpoch
    );
    let snapshot = a.risk.current_snapshot(now, a.market_state.revision)?;
    let position = a.position.core.financial()?;
    let contribution = contribution(position, a.position.cash, a.position.fraction())?;
    if let Some(location) = a.record.checked_old(contribution, &a.layout)? {
        require!(!a.position.core.has_orders(), Fault::StaleMembership);
        let page = pages.witness(location.address(a.market.id, a.record.shard).0, Fault::MissingPreparedPage)?;
        ticks::verify_member(&pages.views[page], &a.layout, &a.record, location, contribution)?;
    } else {
        require!(a.record.indexed == 2 && a.position.core.has_orders(), Fault::StaleMembership);
    }
    pages.finish()?;
    let health = rivalt_v03_core::risk::portfolio_funded(
        a.position.funded_units()?,
        0,
        &[(a.market.id, position, snapshot)],
    )
    .map_err(|_| Fault::Arithmetic)?;
    require!(health.equity < 0, Fault::NoVerifiedDeficit);
    let permit = &mut a.authorization;
    permit.version = VERSION;
    permit.bump = ctx.bumps.authorization;
    permit.domain = *a.domain.address();
    permit.market = a.market.id;
    permit.evidence = *a.evidence.address();
    permit.guardian_role = *a.role.address();
    permit.keeper = keeper;
    permit.named_backstop = named_backstop;
    permit.nonce = nonce;
    permit.expires_at = expires_at;
    permit.generation = a.position.core.generation;
    permit.policy_revision = a.risk.risk_policy_version;
    permit.used = 0;
    emit!(AdlAuthorized {
        schema: VERSION,
        domain: permit.domain,
        market: permit.market,
        epoch: a.evidence.epoch,
        evidence: permit.evidence,
        authorization: *permit.address(),
        guardian: *a.guardian.address(),
        keeper,
        expires_at,
        report_digest,
        named_backstop,
        observed_deficit: -health.equity,
    });
    Ok(())
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct AdlPairGuard {
    pub source_sequence: u64,
    pub opposite_sequence: u64,
    pub opposite_generation: u64,
}

#[derive(Accounts)]
pub struct ExecuteAdlPair {
    pub keeper: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[GUARDIAN],role.key.as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION && role.tag==GUARDIAN && role.market==market.id && role.enabled==1 @ Fault::Authority)]
    pub role: Box<BorshAccount<Role>>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,
        constraint=risk.version==VERSION && risk.market_id==market.id && risk.settlement_status==1 @ Fault::DefaultRestricted)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&risk.default_epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==risk.default_epoch && evidence.policy_revision==risk.risk_policy_version @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,
        constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,address=evidence.position @ Fault::DefaultEpoch,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,
        constraint=record.version==VERSION && record.financial==*position.address() && record.market==market.id && record.cross==0 @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
    #[account(mut,seeds=[b"margin",opposite.owner.as_ref(),&opposite.id.to_le_bytes()],bump=opposite.bump,has_one=domain,
        constraint=opposite.version==VERSION && opposite.mode==0 && opposite.closed==0 && opposite.home_shard==0 @ Fault::Mode)]
    pub opposite: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",opposite.address().as_ref(),&market.id.to_le_bytes(),&opposite_position.sub_id.to_le_bytes()],bump=opposite_position.bump,constraint=opposite_position.margin==*opposite.address() @ Fault::Domain,
        constraint=opposite_position.version==VERSION && opposite_position.closed==0 && opposite_position.core.market==market.id @ Fault::Inactive)]
    pub opposite_position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",opposite_position.address().as_ref()],bump=opposite_record.bump,has_one=domain,
        constraint=opposite_record.version==VERSION && opposite_record.financial==*opposite_position.address() && opposite_record.market==market.id && opposite_record.cross==0 @ Fault::StaleMembership)]
    pub opposite_record: Box<BorshAccount<ExecutionRecord>>,
    #[account(mut,seeds=[b"adl_auth",evidence.address().as_ref(),role.address().as_ref(),&authorization.nonce.to_le_bytes()],bump=authorization.bump,has_one=domain,has_one=evidence,has_one=keeper,
        constraint=authorization.version==VERSION && authorization.market==market.id && authorization.guardian_role==*role.address() && authorization.used==0 @ Fault::Authority)]
    pub authorization: Box<BorshAccount<AdlAuthorization>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    #[account(address=domain.vault @ Fault::Backing)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,has_one=domain,constraint=settlement.version==VERSION && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: Box<BorshAccount<SettlementShard>>,
    #[account(seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: Box<BorshAccount<MarketInsurance>>,
    #[account(seeds=[b"ins_vault",&market.id.to_le_bytes(),domain.mint.as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=domain,has_one=market,has_one=insurance,
        constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: Box<BorshAccount<InsuranceJournal>>,
}

#[event]
pub struct AdlPairClosed {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub authorization: Address,
    pub source: Address,
    pub opposite: Address,
    pub closed_lots: u64,
    pub aggregate_notional: i128,
    pub sacrifice: i128,
    pub collected: i128,
    pub price: i128,
    pub funding_index: i128,
    pub funding_epoch: u64,
    pub opposite_trading: i128,
    pub opposite_funding: i128,
    pub pool_after: i128,
    pub claims_delta: i128,
    pub resources_delta: i128,
    pub external_delta: i128,
}

fn participant(
    margin: &BorshAccount<Margin>,
    ip: &BorshAccount<Isolated>,
    pages: &mut Accounts,
) -> Result<()> {
    require!(margin.reserved == 0, Fault::Obligation);
    if margin.kind == 0 {
        require!(ip.fraction() == 0, Fault::Backing);
    } else {
        takeover::verify_commitment(margin, ip, ip.core.market, pages)?;
    }
    Ok(())
}

/// A named receiver is trusted only for completeness of the guardian's search.
/// Its identity, current membership, exact available capacity and post-transfer
/// admission are independently checked against the actual on-chain accounts.
#[inline(never)]
fn ordinary_receiver_available(
    a: &ExecuteAdlPair,
    pages: &mut Accounts,
    snapshot: Snapshot,
    now: i64,
    address: Address,
) -> Result<bool> {
    let mid = a.market.id;
    let margin_idx = pages.witness(address, Fault::MakerBinding)?;
    let root: Margin = pages.read(margin_idx)?;
    require!(
        root.version == VERSION
            && root.domain == *a.domain.address()
            && root.kind == backstop::BACKSTOP
            && root.closed == 0
            && root.mode == 0
            && root.home_shard == 0
            && key(&[b"margin", root.owner.as_ref(), &root.id.to_le_bytes()]) == address
            && address != *a.margin.address(),
        Fault::MakerBinding
    );
    let position_key = key(&[
        b"iso",
        address.as_ref(),
        &mid.to_le_bytes(),
        &0u16.to_le_bytes(),
    ]);
    let ip_index = pages.witness(position_key, Fault::MakerBinding)?;
    let ip: Isolated = pages.read(ip_index)?;
    require!(
        ip.version == VERSION
            && ip.margin == address
            && ip.core.market == mid
            && ip.closed == 0
            && ip.sub_id == 0,
        Fault::MakerBinding
    );
    let record_idx = pages.witness(
        key(&[b"exec", position_key.as_ref()]),
        Fault::StaleMembership,
    )?;
    let rec: ExecutionRecord = pages.read(record_idx)?;
    require!(
        rec.version == VERSION && rec.financial == position_key,
        Fault::StaleMembership
    );
    let p = ip.core.financial()?;
    let contrib = contribution(p, ip.cash, ip.fraction())?;
    if let Some(loc) = rec.checked_old(contrib, &a.layout)? {
        let witness = pages.witness(loc.address(mid, rec.shard).0, Fault::MissingPreparedPage)?;
        ticks::verify_member(&pages.views[witness], &a.layout, &rec, loc, contrib)?;
    }
    let cap_index = pages.witness(
        key(&[b"backstop_cap", address.as_ref(), &mid.to_le_bytes()]),
        Fault::MakerBinding,
    )?;
    let cap: BackstopCapacity = pages.read(cap_index)?;
    require!(
        cap.version == VERSION
            && cap.margin == address
            && cap.position == position_key
            && cap.market == mid
            && cap.active == 1
            && cap.reserved_base <= cap.max_abs_base,
        Fault::MakerBinding
    );
    let target = p.q + i128::from(a.position.core.q);
    if !cap.notice()?.accepts_new_takeover(now)
        || target.abs() > i128::from(cap.max_abs_base - cap.reserved_base)
    {
        return Ok(false);
    }
    let receiver = Receiver {
        position: p,
        committed_cash: ip.cash.into(),
        reserved_cash: ip.core.reservations.into(),
        reserved_base: cap.reserved_base.into(),
        max_base: cap.max_abs_base.into(),
        stress_atoms: cap.stress_atoms.into(),
    };
    match receiver.accept(
        mid,
        snapshot,
        a.position.core.q.into(),
        ip.fraction().into(),
    ) {
        Ok(_) => Ok(true),
        Err(rivalt_v03_core::Error::Minimum) => Ok(false),
        Err(_) => Err(Fault::Arithmetic.into()),
    }
}

#[inline(never)]
pub(crate) fn pair(ctx: &mut Context<ExecuteAdlPair>, guard: AdlPairGuard) -> Result<()> {
    let mut pages = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    require!(
        now.time < a.authorization.expires_at && now.time < a.role.expiry,
        Fault::Authority
    );
    require!(
        a.authorization.policy_revision == a.risk.risk_policy_version
            && a.evidence.generation == a.authorization.generation
            && a.position.core.generation == a.authorization.generation
            && a.evidence.q != 0,
        Fault::DefaultEpoch
    );
    require!(
        a.position.address() != a.opposite_position.address()
            && a.margin.address() != a.opposite.address(),
        Fault::Alias
    );
    require!(
        a.record.sequence == guard.source_sequence
            && a.opposite_record.sequence == guard.opposite_sequence
            && a.opposite_position.core.generation == guard.opposite_generation,
        Fault::StaleMembership
    );
    participant(&a.margin, &a.position, &mut pages)?;
    participant(&a.opposite, &a.opposite_position, &mut pages)?;
    let snapshot = a.risk.current_snapshot(now, a.market_state.revision)?;
    let pool = i128::try_from(a.settlement.pool_subatoms).map_err(|_| Fault::Backing)?;
    let plan = full_pair(
        snapshot,
        a.position.core.financial()?,
        a.position.funded_units()?,
        a.opposite_position.core.financial()?,
        pool,
    )
    .map_err(|e| {
        if e == rivalt_v03_core::Error::Restricted {
            Fault::IneligibleAdlPair
        } else {
            Fault::Arithmetic
        }
    })?;
    let balances = InsuranceBalances {
        market: a.market.id,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: a.journal.funding_epoch,
            limit_atoms: a.journal.limit_atoms.into(),
            drawn_atoms: a.journal.gross_drawn.into(),
        },
        insurance_tokens: a.insurance_vault.amount().into(),
        insurance_funded: a.insurance.funded.into(),
        custody_tokens: a.vault.amount().into(),
        available_units: pool,
        refund_units: i128::try_from(a.journal.refund_units).map_err(|_| Fault::Backing)?,
    };
    let insurance = balances
        .drawable_atoms(a.risk.funding_epoch)
        .map_err(|_| Fault::Backing)?;
    let affordable = insurance * SCALE >= plan.sacrificed_profit;
    if let Some(receiver) = a.authorization.named_backstop {
        let available = ordinary_receiver_available(a, &mut pages, snapshot, now.time, receiver)?;
        require!(!affordable || !available, Fault::OrdinaryTakeoverAvailable);
    } else {
        require!(!affordable, Fault::OrdinaryTakeoverAvailable);
    }
    // A full pair retires the opposite exposure's generation. Only orders
    // bound to that generation can be cancelled by this authorization.
    let (source_slot, source_orders) = resting::plan_adl_orders(
        &mut pages, *a.margin.address(), *a.position.address(), a.position.core, true,
    )?;
    require!(!source_slot.has_orders() && source_slot.reservations == 0, Fault::Backing);
    let (opposite_slot, opposite_orders) = resting::plan_adl_orders(
        &mut pages,
        *a.opposite.address(),
        *a.opposite_position.address(),
        a.opposite_position.core,
        false,
    )?;
    let moves = [
        (
            0,
            Movement::for_order_state(
                &mut pages, &a.layout, &a.record, &a.position, Position::default(), 0, 0, false,
            )?,
        ),
        (
            1,
            Movement::for_order_state(
                &mut pages,
                &a.layout,
                &a.opposite_record,
                &a.opposite_position,
                plan.opposite_after,
                a.opposite_position.cash,
                a.opposite_position.fraction(),
                opposite_slot.has_orders(),
            )?,
        ),
    ];
    #[cfg(feature = "local-recovery-shadow")]
    let shadow = {
        let mut batch = shadow::Batch::new(&a.layout);
        batch.capture(&mut pages, *a.position.address(), &a.position.core, a.position.fraction(), false)?;
        batch.capture(&mut pages, *a.opposite_position.address(), &a.opposite_position.core, a.opposite_position.fraction(), false)?;
        batch
    };
    pages.finish()?;
    let locations = apply_movements(&mut pages, &a.layout, &moves)?;
    a.record.indexed = 0;
    a.record.set_location(locations[0]);
    a.opposite_record.indexed = if opposite_slot.has_orders() { 2 } else { 0 };
    a.opposite_record.set_location(locations[1]);
    let allocated = a.ledger.allocated()?;
    let cash = a.position.cash;
    a.ledger.active_atoms = a
        .ledger
        .active_atoms
        .checked_sub(cash)
        .ok_or(Fault::Backing)?;
    a.ledger.settlement_atoms = a
        .ledger
        .settlement_atoms
        .checked_add(cash)
        .ok_or(Fault::Backing)?;
    require!(
        a.ledger.allocated()? == allocated && allocated <= a.vault.amount(),
        Fault::Backing
    );
    a.position.cash = 0;
    a.position.set_fraction(0)?;
    a.position.core = source_slot;
    a.position.core.apply(Position::default())?;
    a.opposite_position.core = opposite_slot;
    a.opposite_position.core.apply(plan.opposite_after)?;
    a.settlement.pool_subatoms = plan.pool_after.try_into().map_err(|_| Fault::Backing)?;
    advance(&mut a.record.sequence)?;
    advance(&mut a.opposite_record.sequence)?;
    advance(&mut a.margin.sequence)?;
    advance(&mut a.opposite.sequence)?;
    advance(&mut a.record.order_nonce)?;
    advance(&mut a.opposite_record.order_nonce)?;
    advance(&mut a.ledger.sequence)?;
    advance(&mut a.settlement.sequence)?;
    a.authorization.used = 1;
    source_orders.commit(&mut pages, *a.margin.address(), *a.position.address(), &source_slot)?;
    opposite_orders.commit(&mut pages, *a.opposite.address(), *a.opposite_position.address(), &opposite_slot)?;
    #[cfg(feature = "local-recovery-shadow")]
    {
        shadow.commit(&mut pages, *a.position.address(), &a.position.core, a.position.fraction(), false)?;
        shadow.commit(&mut pages, *a.opposite_position.address(), &a.opposite_position.core, a.opposite_position.fraction(), false)?;
    }
    emit!(AdlPairClosed {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        epoch: a.risk.default_epoch,
        authorization: *a.authorization.address(),
        source: *a.position.address(),
        opposite: *a.opposite_position.address(),
        closed_lots: plan.closed_lots.try_into().map_err(|_| Fault::Arithmetic)?,
        aggregate_notional: plan.aggregate_notional,
        sacrifice: plan.sacrificed_profit,
        collected: plan.collected_units,
        price: snapshot.price,
        funding_index: snapshot.index,
        funding_epoch: a.risk.funding_epoch,
        opposite_trading: plan.opposite_after.trading,
        opposite_funding: plan.opposite_after.funding,
        pool_after: plan.pool_after,
        claims_delta: plan.journal.claims,
        resources_delta: plan.journal.resources,
        external_delta: plan.journal.adjustment
    });
    Ok(())
}

#[derive(Accounts)]
pub struct EnterDefaultRecovery {
    pub guardian: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[GUARDIAN],guardian.address().as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION && role.tag==GUARDIAN && role.market==market.id && role.key==*guardian.address() && role.enabled==1 @ Fault::Authority)]
    pub role: Box<BorshAccount<Role>>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,
        constraint=risk.version==VERSION && risk.market_id==market.id && risk.settlement_status==1 @ Fault::DefaultRestricted)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&risk.default_epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==risk.default_epoch && evidence.policy_revision==risk.risk_policy_version @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,
        constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,address=evidence.position @ Fault::DefaultEpoch,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,
        constraint=record.version==VERSION && record.financial==*position.address() && record.market==market.id && record.cross==0 @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
}

#[event]
pub struct DefaultRecoveryEntered {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub evidence: Address,
    pub position: Address,
    pub guardian: Address,
    pub deficit: i128,
    pub risk_sequence: u64,
    pub policy_revision: u64,
}

#[inline(never)]
pub(crate) fn enter_recovery(ctx: &mut Context<EnterDefaultRecovery>) -> Result<()> {
    let mut pages = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    require!(now.time < a.role.expiry, Fault::Authority);
    require!(
        a.evidence.generation == a.position.core.generation && a.evidence.deficit > 0,
        Fault::DefaultEpoch
    );
    let snapshot = a.risk.current_snapshot(now, a.market_state.revision)?;
    let p = a.position.core.financial()?;
    let c = contribution(p, a.position.cash, a.position.fraction())?;
    if let Some(loc) = a.record.checked_old(c, &a.layout)? {
        let page = pages.witness(
            loc.address(a.market.id, a.record.shard).0,
            Fault::MissingPreparedPage,
        )?;
        ticks::verify_member(&pages.views[page], &a.layout, &a.record, loc, c)?;
    }
    pages.finish()?;
    let health = rivalt_v03_core::risk::portfolio_funded(
        a.position.funded_units()?,
        0,
        &[(a.market.id, p, snapshot)],
    )
    .map_err(|_| Fault::Arithmetic)?;
    require!(health.equity < 0, Fault::NoVerifiedDeficit);
    a.risk.settlement_status = 2;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    emit!(DefaultRecoveryEntered {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        epoch: a.risk.default_epoch,
        evidence: *a.evidence.address(),
        position: *a.position.address(),
        guardian: *a.guardian.address(),
        deficit: -health.equity,
        risk_sequence: a.risk.sequence,
        policy_revision: a.risk.risk_policy_version
    });
    Ok(())
}
