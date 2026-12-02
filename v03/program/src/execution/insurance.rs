//! Local P06 full insurance coverage for an already closed, cash-exhausted isolated debt.
use super::*;
use anchor_spl::{
    mint::Mint,
    token::{Token, TokenAccount},
};
use rivalt_v03_core::{
    default::{DefaultEvidence, MarketPolicy, SettlementStatus},
    resolution::{CaseId, DrawBudget, InsuranceBalances, InsuranceReservation, WrittenOffDebt},
};

#[account(borsh)]
#[derive(InitSpace)]
pub struct InsuranceJournal {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: Address,
    pub insurance: Address,
    pub shard: u16,
    pub limit_atoms: u64,
    pub funding_epoch: u64,
    pub gross_drawn: u64,
    pub refund_units: u128,
    pub drawn_total: u128,
    pub refunded_total: u128,
    pub written_off_units: u128,
    pub sequence: u64,
}

#[derive(Accounts)]
pub struct InitializeInsuranceJournal {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: BorshAccount<MarketInsurance>,
    #[account(init,payer=governance,space=8+InsuranceJournal::INIT_SPACE,seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub journal: BorshAccount<InsuranceJournal>,
    pub system_program: Program<System>,
}

pub(crate) fn initialize(ctx: &mut Context<InitializeInsuranceJournal>, limit: u64) -> Result<()> {
    require!(limit <= MAX_ATOMS, Fault::Amount);
    let a = &mut ctx.accounts;
    a.journal.version = VERSION;
    a.journal.bump = ctx.bumps.journal;
    a.journal.domain = *a.domain.address();
    a.journal.market = *a.market.address();
    a.journal.insurance = *a.insurance.address();
    a.journal.limit_atoms = limit;
    Ok(())
}

#[derive(Accounts)]
#[instruction(epoch:u64)]
pub struct InsureFlatDefault {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: Box<BorshAccount<Domain>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status>=2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
    #[account(mut,seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: Box<BorshAccount<MarketInsurance>>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: Canonical insurance authority of this market.
    #[account(seeds=[b"ins_auth",&market.id.to_le_bytes()],bump=insurance.signer_bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(mut,seeds=[b"ins_vault",&market.id.to_le_bytes(),mint.address().as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,
        constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    /// CHECK: canonical vault signing authority; only clearing supplies its signer seeds.
    #[account(seeds=[b"vault_auth",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=domain.signer_bump)]
    pub vault_authority: UncheckedAccount,
    #[account(mut,seeds=[b"vault",&domain.id.to_le_bytes(),&0u16.to_le_bytes(),mint.address().as_ref()],bump=domain.vault_bump,
        address=domain.vault @ Fault::Mint,token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,has_one=domain,constraint=settlement.version==VERSION && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: Box<BorshAccount<SettlementShard>>,
    #[account(mut,seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=insurance,has_one=market,has_one=domain,constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: Box<BorshAccount<InsuranceJournal>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==epoch && evidence.policy_revision==risk.risk_policy_version @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    pub token_program: Program<Token>,
}

fn verify_vaults(a: &mut InsureFlatDefault, plan: InsuranceBalances) -> Result<()> {
    a.vault.revalidate_after_cpi()?;
    a.insurance_vault.revalidate_after_cpi()?;
    require!(
        i128::from(a.vault.amount()) == plan.custody_tokens
            && i128::from(a.insurance_vault.amount()) == plan.insurance_tokens,
        Fault::Backing
    );
    Ok(())
}

#[inline(never)]
pub(crate) fn insure(
    ctx: &mut Context<InsureFlatDefault>,
    epoch: u64,
    generation: u64,
    record_sequence: u64,
) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        a.risk.default_epoch == epoch && a.risk.settlement_status == 1,
        Fault::DefaultEpoch
    );
    require!(
        a.position.core.generation == generation && a.record.sequence == record_sequence,
        Fault::StaleMembership
    );
    require!(
        a.position.core.q == 0 && a.position.cash == 0 && a.position.core.reservations == 0,
        Fault::Obligation
    );
    let position = a.position.core.financial()?;
    require!(
        a.record
            .checked_old(contribution(position, 0)?, &a.layout)?
            .is_none(),
        Fault::StaleMembership
    );
    let snap = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    let health = rivalt_v03_core::risk::portfolio(0, 0, &[(a.market.id, position, snap)])
        .map_err(|_| Fault::Arithmetic)?;
    require!(health.equity < 0, Fault::NoVerifiedDeficit);
    let face = health.equity.checked_neg().ok_or(Fault::Arithmetic)?;
    let id = CaseId {
        market: a.market.id,
        custody_shard: a.ledger.shard,
        epoch,
        obligation: a.position.address().to_bytes(),
        generation,
    };
    let evidence = DefaultEvidence {
        policy: MarketPolicy {
            market: a.market.id,
            status: SettlementStatus::Pending,
            epoch,
            revision: a.risk.risk_policy_version,
        },
        deficit: face,
    };
    let (debt, empty, writeoff) = WrittenOffDebt::from_flat_position(id, evidence, position, 0)
        .map_err(|_| Fault::Obligation)?;
    let prior = InsuranceBalances {
        market: a.market.id,
        custody_shard: a.ledger.shard,
        budget: DrawBudget {
            funding_epoch: a.journal.funding_epoch,
            limit_atoms: a.journal.limit_atoms.into(),
            drawn_atoms: a.journal.gross_drawn.into(),
        },
        insurance_tokens: a.insurance_vault.amount().into(),
        insurance_funded: a.insurance.funded.into(),
        custody_tokens: a.vault.amount().into(),
        available_units: i128::try_from(a.settlement.pool_subatoms).map_err(|_| Fault::Backing)?,
        refund_units: i128::try_from(a.journal.refund_units).map_err(|_| Fault::Backing)?,
    };
    let allocated = a.ledger.allocated()?;
    require!(a.vault.amount() >= allocated, Fault::Backing);
    let (reserve, drawn, _) = InsuranceReservation::draw(id, prior, face, a.risk.funding_epoch)
        .map_err(|_| Fault::InsuranceLimit)?;
    let (_, after, _) = reserve.settle(debt, drawn).map_err(|_| Fault::Backing)?;
    let draw = u64::try_from(prior.insurance_tokens - drawn.insurance_tokens)
        .map_err(|_| Fault::Arithmetic)?;
    let refund = u64::try_from(after.insurance_tokens - drawn.insurance_tokens)
        .map_err(|_| Fault::Arithmetic)?;
    let market_bytes = a.market.id.to_le_bytes();
    let ins_bump = [a.insurance.signer_bump];
    let ins_seeds: &[&[u8]] = &[b"ins_auth", &market_bytes, &ins_bump];
    token::transfer_checked(
        CpiContext::new_with_signer(
            a.token_program.address(),
            TransferChecked {
                from: a.insurance_vault.try_to_cpi_handle_mut()?,
                to: a.vault.try_to_cpi_handle_mut()?,
                mint: a.mint.to_cpi_handle(),
                authority: a.insurance_authority.to_cpi_handle(),
            },
            &[ins_seeds],
        ),
        draw,
        6,
    )?;
    verify_vaults(a, drawn)?;
    if refund > 0 {
        let domain_id = a.domain.id.to_le_bytes();
        let vault_bump = [a.domain.signer_bump];
        let vault_seeds: &[&[u8]] = &[b"vault_auth", &domain_id, &[0, 0], &vault_bump];
        token::transfer_checked(
            CpiContext::new_with_signer(
                a.token_program.address(),
                TransferChecked {
                    from: a.vault.try_to_cpi_handle_mut()?,
                    to: a.insurance_vault.try_to_cpi_handle_mut()?,
                    mint: a.mint.to_cpi_handle(),
                    authority: a.vault_authority.to_cpi_handle(),
                },
                &[vault_seeds],
            ),
            refund,
            6,
        )?;
        verify_vaults(a, after)?;
    }
    let net = draw.checked_sub(refund).ok_or(Fault::Arithmetic)?;
    a.ledger.settlement_atoms = a
        .ledger
        .settlement_atoms
        .checked_add(net)
        .ok_or(Fault::Arithmetic)?;
    require!(
        allocated.checked_add(net) == Some(a.ledger.allocated()?)
            && a.vault.amount() >= a.ledger.allocated()?,
        Fault::Backing
    );
    a.insurance.funded = u64::try_from(after.insurance_funded).map_err(|_| Fault::Backing)?;
    a.settlement.pool_subatoms =
        u128::try_from(after.available_units).map_err(|_| Fault::Backing)?;
    a.position.core.apply(empty)?;
    advance(&mut a.record.sequence)?;
    advance(&mut a.margin.sequence)?;
    advance(&mut a.settlement.sequence)?;
    advance(&mut a.ledger.sequence)?;
    advance(&mut a.insurance.sequence)?;
    advance(&mut a.journal.sequence)?;
    a.journal.funding_epoch = after.budget.funding_epoch;
    a.journal.gross_drawn =
        u64::try_from(after.budget.drawn_atoms).map_err(|_| Fault::Arithmetic)?;
    a.journal.refund_units = u128::try_from(after.refund_units).map_err(|_| Fault::Arithmetic)?;
    a.journal.drawn_total = a
        .journal
        .drawn_total
        .checked_add(u128::from(draw))
        .ok_or(Fault::Arithmetic)?;
    a.journal.refunded_total = a
        .journal
        .refunded_total
        .checked_add(u128::from(refund))
        .ok_or(Fault::Arithmetic)?;
    a.journal.written_off_units = a
        .journal
        .written_off_units
        .checked_add(u128::try_from(writeoff.claims).map_err(|_| Fault::Arithmetic)?)
        .ok_or(Fault::Arithmetic)?;
    emit!(FlatDefaultInsured {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        epoch,
        generation,
        position: *a.position.address(),
        record_sequence: a.record.sequence,
        funding_epoch: a.risk.funding_epoch,
        source: *a.insurance_vault.address(),
        destination: *a.vault.address(),
        draw,
        refund,
        face_units: face,
        refund_units: a.journal.refund_units,
        available_units: a.settlement.pool_subatoms,
        source_atoms: a.insurance_vault.amount(),
        custody_atoms: a.vault.amount(),
        funded_atoms: a.insurance.funded,
        gross_drawn: a.journal.gross_drawn,
        journal_sequence: a.journal.sequence
    });
    Ok(())
}

#[event]
pub struct FlatDefaultInsured {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub generation: u64,
    pub position: Address,
    pub record_sequence: u64,
    pub funding_epoch: u64,
    pub source: Address,
    pub destination: Address,
    pub draw: u64,
    pub refund: u64,
    pub face_units: i128,
    pub refund_units: u128,
    pub available_units: u128,
    pub source_atoms: u64,
    pub custody_atoms: u64,
    pub funded_atoms: u64,
    pub gross_drawn: u64,
    pub journal_sequence: u64,
}
