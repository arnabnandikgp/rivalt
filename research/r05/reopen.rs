//! Disposable layout for a fresh isolated-only market. No CPI and no fund movement.
use super::*;
use anchor_spl::token::TokenAccount;
use rivalt_v03_core::{risk::portfolio_funded, takeover::Receiver, SCALE};

#[derive(Accounts)]
#[instruction(epoch:u64)]
pub struct ReconcileIsolated {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: Box<BorshAccount<Domain>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.id==8 && market.cross_eligible==0 @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==epoch @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    #[account(address=domain.vault @ Fault::Backing)]
    pub vault: Box<Account<TokenAccount>>,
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
}

#[inline(never)]
fn verify_pair(
    a: &ReconcileIsolated,
    all: &Accounts,
    i: usize,
    snap: Snapshot,
) -> Result<(u128, bool)> {
    let ip: Isolated = all.read(i)?;
    let r: ExecutionRecord = all.read(i + 1)?;
    let k = *all.views[i].address();
    let mid = a.market.id;
    require!(
        k == key(&[
            b"iso",
            ip.margin.as_ref(),
            &mid.to_le_bytes(),
            &ip.sub_id.to_le_bytes()
        ]) && *all.views[i + 1].address() == key(&[b"exec", k.as_ref()])
            && r.version == VERSION
            && ip.version == VERSION
            && ip.closed == 0
            && r.financial == k
            && r.domain == *a.domain.address()
            && r.market == mid
            && ip.core.market == mid
            && r.cross == 0,
        Fault::StaleMembership
    );
    require!(
        ip.core.q == 0
            && r.indexed == 0
            && ip.core.reservations == 0
            && !ip.core.has_orders()
            && ip.fraction() == 0,
        Fault::Obligation
    );
    let p = ip.core.financial()?;
    let claim = portfolio_funded(0, 0, &[(mid, p, snap)])
        .map_err(|_| Fault::Arithmetic)?
        .equity;
    require!(claim >= 0 && claim % SCALE == 0, Fault::Obligation);
    let cap = &a.capacity;
    let standby = k == cap.position;
    if standby {
        require!(
            ip.margin == cap.margin
                && cap.active == 1
                && cap.exit_after == 0
                && cap.reserved_base == 0
                && claim == 0,
            Fault::BackstopNotice
        );
        let receiver = Receiver {
            position: p,
            committed_cash: ip.cash.into(),
            reserved_cash: 0,
            max_base: cap.max_abs_base.into(),
            reserved_base: 0,
            stress_atoms: cap.stress_atoms.into(),
        };
        for sign in [-1, 1] {
            receiver
                .accept(mid, snap, sign, 0)
                .map_err(|_| Fault::Capacity)?;
        }
    }
    Ok((claim as u128, standby))
}

#[inline(never)]
pub(crate) fn reconcile(
    ctx: &mut Context<ReconcileIsolated>,
    epoch: u64,
    revision: u64,
) -> Result<()> {
    let all = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let r = &a.risk;
    require!(
        r.isolated_default
            && r.cross_holds == 0
            && epoch == r.default_epoch
            && revision == r.risk_policy_version
            && r.accepts_evidence_revision(a.evidence.policy_revision),
        Fault::DefaultEpoch
    );
    let snap = r.current_snapshot(orders::now()?, a.market_state.revision)?;
    let n = a.layout.prepared;
    require!(
        n > 0 && n <= 24 && all.views.len() == 2 * n as usize,
        Fault::IncompletePortfolio
    );
    let mut total = 0u128;
    let mut ready = false;
    let mut observed = false;
    // Accounts::new disallows duplicate views. Paired canonical records prove membership.
    for i in (0..all.views.len()).step_by(2) {
        let (claim, standby) = verify_pair(a, &all, i, snap)?;
        total = total.checked_add(claim).ok_or(Fault::Arithmetic)?;
        ready |= standby;
        observed |= *all.views[i].address() == a.evidence.position;
    }
    require!(observed && ready, Fault::IncompletePortfolio);
    let j = &a.journal;
    require!(
        a.vault.amount() >= a.ledger.allocated()?
            && a.settlement.dust_subatoms == 0
            && total == a.settlement.pool_subatoms
            && total <= u128::from(a.ledger.settlement_atoms) * SCALE as u128
            && j.refund_units == 0
            && a.insurance.funded > 0
            && a.insurance_vault.amount() >= a.insurance.funded
            && j.funding_epoch == r.funding_epoch
            && j.gross_drawn < j.limit_atoms,
        Fault::Backing
    );
    a.risk.settlement_status = 0;
    a.risk.isolated_default = false;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    Ok(())
}
