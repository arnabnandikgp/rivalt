//! Research-only award budget over two authenticated passes. A completed
//! report describes the pages visited. It confers no payment or reopening authority.
#[cfg(feature = "research-gpr-budget")]
use super::gpr_totals::Totals;
use super::*;

#[account(borsh)]
#[derive(InitSpace)]
pub struct FlatBudget {
    pub census: Address,
    pub sponsor: Address,
    pub trial: u64,
    pub gross: u64,
    pub reserve: u64,
    pub assigned: u64,
    pub residual_numerators: u128,
    pub visited_face: u64,
    pub next: u8,
    pub digest: [u8; 32],
    pub source_digest: [u8; 32],
    pub terminal: bool,
    pub owners: u32,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct FlatBudgetOwner {
    pub budget: Address,
    pub owner: Address,
    pub face: u64,
}

#[derive(Accounts)]
#[instruction(trial:u64)]
pub struct BeginFlatBudget {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(has_one=sponsor,seeds=[b"gpr_scan",census.market.as_ref(),&census.epoch.to_le_bytes(),sponsor.address().as_ref()],bump)]
    pub census: BorshAccount<FlatCensus>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.cross_eligible==2 && *market.address()==census.market @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,constraint=settlement.version==VERSION && settlement.domain==market.domain && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: BorshAccount<SettlementShard>,
    #[account(init,payer=sponsor,space=8+FlatBudget::INIT_SPACE,seeds=[b"gpr_budget",census.address().as_ref(),&trial.to_le_bytes()],bump)]
    pub budget: BorshAccount<FlatBudget>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
#[instruction(owner:Address)]
pub struct OpenFlatBudgetOwner {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(mut,has_one=sponsor,constraint=!budget.terminal @ Fault::Obligation)]
    pub budget: BorshAccount<FlatBudget>,
    #[account(init,payer=sponsor,space=8+FlatBudgetOwner::INIT_SPACE,seeds=[b"gpr_budget_owner",budget.address().as_ref(),owner.as_ref()],bump)]
    pub record: BorshAccount<FlatBudgetOwner>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct VisitFlatBudget {
    #[account(has_one=market,seeds=[b"gpr_scan",market.address().as_ref(),&census.epoch.to_le_bytes(),census.sponsor.as_ref()],bump)]
    pub census: BorshAccount<FlatCensus>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(mut,has_one=census,constraint=!budget.terminal @ Fault::Obligation)]
    pub budget: BorshAccount<FlatBudget>,
    #[account(mut,has_one=budget,seeds=[b"gpr_budget_owner",budget.address().as_ref(),record.owner.as_ref()],bump)]
    pub record: BorshAccount<FlatBudgetOwner>,
}

#[derive(Accounts)]
pub struct FinishFlatBudget {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(has_one=market,seeds=[b"gpr_scan",market.address().as_ref(),&census.epoch.to_le_bytes(),census.sponsor.as_ref()],bump)]
    pub census: BorshAccount<FlatCensus>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id && risk.settlement_status==2 && risk.default_epoch==census.epoch @ Fault::DefaultEpoch)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,constraint=settlement.version==VERSION && settlement.domain==market.domain && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: BorshAccount<SettlementShard>,
    #[account(mut,has_one=census,constraint=!budget.terminal @ Fault::Obligation)]
    pub budget: BorshAccount<FlatBudget>,
}

#[derive(Accounts)]
pub struct EndFlatBudget {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(mut,has_one=sponsor)]
    pub budget: BorshAccount<FlatBudget>,
}

#[derive(Accounts)]
pub struct CloseFlatBudgetOwner {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(mut,has_one=sponsor,constraint=budget.terminal @ Fault::Obligation)]
    pub budget: BorshAccount<FlatBudget>,
    #[account(mut,close=sponsor,has_one=budget)]
    pub record: BorshAccount<FlatBudgetOwner>,
}

#[derive(Accounts)]
pub struct CloseFlatBudget {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(mut,close=sponsor,has_one=sponsor,constraint=budget.terminal && budget.owners==0 @ Fault::Obligation)]
    pub budget: BorshAccount<FlatBudget>,
}

#[cfg(feature = "research-gpr-budget")]
#[event]
pub struct FlatBudgetMeasured {
    pub market: Address,
    pub epoch: u64,
    pub gross: u64,
    pub reserve: u64,
    pub assigned: u64,
    pub dust: u64,
    pub digest: [u8; 32],
}

#[cfg(feature = "research-gpr-budget")]
pub(crate) fn begin(ctx: &mut Context<BeginFlatBudget>, trial: u64) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    let a = &mut ctx.accounts;
    let c = &a.census;
    require!(
        c.next == c.members && c.members > 0,
        Fault::IncompletePortfolio
    );
    require!(
        c.settlement_sequence == a.settlement.sequence,
        Fault::StaleMembership
    );
    let reserve = gpr::whole(a.settlement.pool_subatoms)?;
    require!(
        c.debts > 0 && reserve.checked_add(c.debts) == Some(c.credits),
        Fault::Backing
    );
    let b = &mut a.budget;
    b.census = *c.address();
    b.sponsor = *a.sponsor.address();
    b.trial = trial;
    b.source_digest = c.digest;
    b.gross = internal_units(c.credits)?;
    b.reserve = internal_units(reserve)?;
    Ok(())
}

// The existing first pass admits only whole-token-atom faces. Price the
// resulting awards at clearing's finest internal precision, with checked bounds.
#[cfg(feature = "research-gpr-budget")]
fn internal_units(atoms: u64) -> Result<u64> {
    atoms
        .checked_mul(rivalt_v03_core::SCALE as u64)
        .ok_or_else(|| Fault::Arithmetic.into())
}

#[cfg(feature = "research-gpr-budget")]
pub(crate) fn open_owner(ctx: &mut Context<OpenFlatBudgetOwner>, owner: Address) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    let a = &mut ctx.accounts;
    a.record.owner = owner;
    a.record.budget = *a.budget.address();
    a.budget.owners = a.budget.owners.checked_add(1).ok_or(Fault::Arithmetic)?;
    Ok(())
}

#[cfg(feature = "research-gpr-budget")]
pub(crate) fn visit(ctx: &mut Context<VisitFlatBudget>, at: u8) -> Result<()> {
    let mut rows = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let b = &mut a.budget;
    require!(
        at == b.next
            && usize::from(a.census.members) == a.registry.members.len()
            && a.census.digest == b.source_digest,
        Fault::StaleMembership
    );
    let member = a
        .registry
        .members
        .get(usize::from(at))
        .ok_or(Fault::IncompletePortfolio)?;
    require!(member.owner == a.record.owner, Fault::Authority);
    let (i, pos) = gpr::flat_source(&mut rows, member, a.market.id, false)?;
    rows.finish()?;
    let face = u64::try_from(pos.core.trading.max(0)).map_err(|_| Fault::Arithmetic)?;
    // Source and owner are independently authenticated. Unresolved committed
    // or previous-generation claims need their own attribution adapter.
    require!(
        face == 0 || (member.kind == 0 && member.pending_epoch == 0 && pos.closed == 0),
        Fault::Profile
    );
    let totals = Totals {
        assigned: b.assigned,
        residual_numerators: b.residual_numerators,
    }
    .visit(b.gross, b.reserve, a.record.face, face)
    .ok_or(Fault::Arithmetic)?;
    a.record.face = a.record.face.checked_add(face).ok_or(Fault::Arithmetic)?;
    b.assigned = totals.assigned;
    b.residual_numerators = totals.residual_numerators;
    b.visited_face = b.visited_face.checked_add(face).ok_or(Fault::Arithmetic)?;
    b.digest = gpr_scan::extend(&b.digest, member, &rows.views[i])?;
    b.next = at.checked_add(1).ok_or(Fault::Arithmetic)?;
    Ok(())
}

#[cfg(feature = "research-gpr-budget")]
pub(crate) fn finish(ctx: &mut Context<FinishFlatBudget>) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    let a = &mut ctx.accounts;
    let b = &mut a.budget;
    let c = &a.census;
    require!(
        b.next == c.members
            && c.next == c.members
            && usize::from(c.members) == a.registry.members.len(),
        Fault::IncompletePortfolio
    );
    let snap = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    require!(
        b.digest == c.digest
            && b.source_digest == c.digest
            && b.visited_face == b.gross
            && b.gross == internal_units(c.credits)?
            && u128::from(b.reserve) == a.settlement.pool_subatoms
            && c.settlement_sequence == a.settlement.sequence
            && c.config_revision == a.market_state.revision
            && c.policy_revision == a.risk.risk_policy_version
            && c.funding_epoch == a.risk.funding_epoch
            && c.price == snap.price
            && c.index == snap.index,
        Fault::StaleMembership
    );
    let dust = Totals {
        assigned: b.assigned,
        residual_numerators: b.residual_numerators,
    }
    .dust(b.gross, b.reserve)
    .ok_or(Fault::Backing)?;
    b.terminal = true;
    emit!(FlatBudgetMeasured {
        market: *a.market.address(),
        epoch: c.epoch,
        gross: b.gross,
        reserve: b.reserve,
        assigned: b.assigned,
        dust,
        digest: b.digest
    });
    Ok(())
}
