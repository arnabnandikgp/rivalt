//! Governance-only requalification in the private isolated fixture. Moves no money.
use super::*;
use anchor_spl::token::TokenAccount;
#[cfg(feature = "local-recovery")]
use rivalt_v03_core::{
    obligations::{live::observe, Layout},
    takeover::Receiver,
};

#[derive(Accounts)]
pub struct ResumeIsolated {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: Box<BorshAccount<Domain>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==0 @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    #[account(seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,has_one=domain,constraint=settlement.version==VERSION && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: Box<BorshAccount<SettlementShard>>,
    #[account(seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: Box<BorshAccount<MarketInsurance>>,
    #[account(seeds=[b"ins_vault",&market.id.to_le_bytes(),domain.mint.as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=domain,has_one=market,has_one=insurance,
        constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: Box<BorshAccount<InsuranceJournal>>,
    #[account(seeds=[b"backstop_cap",capacity.margin.as_ref(),&market.id.to_le_bytes()],bump=capacity.bump,constraint=capacity.version==VERSION && capacity.market==market.id @ Fault::Version)]
    pub capacity: Box<BorshAccount<BackstopCapacity>>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,address=capacity.margin,
        constraint=margin.version==VERSION && margin.kind==backstop::BACKSTOP && margin.mode==0 && margin.home_shard==0 && margin.closed==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=position.bump,has_one=margin,address=capacity.position,
        constraint=position.version==VERSION && position.closed==0 && position.sub_id==0 && position.core.market==market.id @ Fault::Version)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,
        constraint=record.version==VERSION && record.financial==*position.address() && record.market==market.id && record.cross==0 && record.indexed==0 @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
}

#[event]
pub struct IsolatedResumed {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub policy_revision: u64,
    pub risk_sequence: u64,
    pub capacity: Address,
    pub lots: u64,
    pub insurance_floor: u64,
}

#[cfg(feature = "local-recovery")]
#[inline(never)]
pub(crate) fn resume(
    ctx: &mut Context<ResumeIsolated>,
    epoch: u64,
    revision: u64,
    lots: u64,
    insurance_floor: u64,
) -> Result<()> {
    let mut all = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let r = &a.risk;
    require!(
        epoch > 0 && epoch == r.default_epoch && revision == r.risk_policy_version,
        Fault::DefaultEpoch
    );
    let snap = r.current_snapshot(orders::now()?, a.market_state.revision)?;
    paused::evidence(&mut all, *a.domain.address(), a.market.id, r)?;
    let vault = paused::custody(&mut all, &a.domain)?;
    let layout = Layout {
        market: a.market.id,
        shards: a.layout.shards,
    };
    let rows = paused::registers(&mut all, layout)?;
    all.finish()?;
    let total = observe(layout, &rows, None).map_err(|_| Fault::IncompletePortfolio)?;
    require!(
        total.flat_credit() == Some(0)
            && a.settlement.pool_subatoms == 0
            && a.settlement.dust_subatoms == 0
            && a.journal.refund_units == 0
            && a.ledger.settlement_atoms == 0
            && vault >= a.ledger.allocated()?,
        Fault::Obligation
    );
    let j = &a.journal;
    require!(
        insurance_floor > 0
            && a.insurance.funded >= insurance_floor
            && a.insurance_vault.amount() >= a.insurance.funded
            && j.funding_epoch == r.funding_epoch
            && j.limit_atoms
                .checked_sub(j.gross_drawn)
                .is_some_and(|v| v >= insurance_floor),
        Fault::Backing
    );
    let cap = &a.capacity;
    let ip = &a.position;
    require!(
        cap.active == 1
            && cap.exit_after == 0
            && cap.reserved_base == 0
            && ip.core.clear()
            && ip.fraction() == 0
            && lots > 0,
        Fault::BackstopNotice
    );
    let receiver = Receiver {
        position: ip.core.financial()?,
        committed_cash: ip.cash.into(),
        reserved_cash: 0,
        max_base: cap.max_abs_base.into(),
        reserved_base: 0,
        stress_atoms: cap.stress_atoms.into(),
    };
    for sign in [-1, 1] {
        receiver
            .accept(a.market.id, snap, sign * i128::from(lots), 0)
            .map_err(|_| Fault::Capacity)?;
    }
    a.risk.settlement_status = 0;
    a.risk.isolated_default = false;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    emit!(IsolatedResumed {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        epoch,
        policy_revision: a.risk.risk_policy_version,
        risk_sequence: a.risk.sequence,
        capacity: *a.capacity.address(),
        lots,
        insurance_floor,
    });
    Ok(())
}
