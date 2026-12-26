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
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==epoch && risk.accepts_evidence_revision(evidence.policy_revision) @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    pub token_program: Program<Token>,
}

/// Shared physical insurance settlement. Each entry point validates its PDAs and passes
/// balances derived from the independently verified obligation.
pub(super) struct InsuranceAccounts<'a> {
    pub insurance: &'a mut BorshAccount<MarketInsurance>,
    pub journal: &'a mut BorshAccount<InsuranceJournal>,
    pub mint: &'a Account<Mint>,
    pub insurance_authority: &'a UncheckedAccount,
    pub insurance_vault: &'a mut Account<TokenAccount>,
    pub vault_authority: &'a UncheckedAccount,
    pub token_program: &'a Program<Token>,
}

#[derive(Clone, Copy)]
pub(super) struct InsuranceMovement {
    pub draw: u64,
    pub refund: u64,
}

impl InsuranceAccounts<'_> {
    pub(super) fn balances(
        &self,
        market: u32,
        shard: u16,
        vault: &Account<TokenAccount>,
        available: u128,
    ) -> Result<InsuranceBalances> {
        Ok(InsuranceBalances {
            market,
            custody_shard: shard,
            budget: DrawBudget {
                funding_epoch: self.journal.funding_epoch,
                limit_atoms: self.journal.limit_atoms.into(),
                drawn_atoms: self.journal.gross_drawn.into(),
            },
            insurance_tokens: self.insurance_vault.amount().into(),
            insurance_funded: self.insurance.funded.into(),
            custody_tokens: vault.amount().into(),
            available_units: i128::try_from(available).map_err(|_| Fault::Backing)?,
            refund_units: i128::try_from(self.journal.refund_units).map_err(|_| Fault::Backing)?,
        })
    }

    fn verify_vaults(
        &mut self,
        vault: &mut Account<TokenAccount>,
        plan: InsuranceBalances,
    ) -> Result<()> {
        vault.revalidate_after_cpi()?;
        self.insurance_vault.revalidate_after_cpi()?;
        require!(
            i128::from(vault.amount()) == plan.custody_tokens
                && i128::from(self.insurance_vault.amount()) == plan.insurance_tokens,
            Fault::Backing
        );
        Ok(())
    }

    #[inline(never)]
    pub(super) fn transfer(
        &mut self,
        domain: &Domain,
        vault: &mut Account<TokenAccount>,
        prior: InsuranceBalances,
        drawn: InsuranceBalances,
        after: InsuranceBalances,
        face: i128,
    ) -> Result<InsuranceMovement> {
        let draw = u64::try_from(prior.insurance_tokens - drawn.insurance_tokens)
            .map_err(|_| Fault::Arithmetic)?;
        let refund = u64::try_from(after.insurance_tokens - drawn.insurance_tokens)
            .map_err(|_| Fault::Arithmetic)?;
        let market_bytes = prior.market.to_le_bytes();
        let ins_bump = [self.insurance.signer_bump];
        let ins_seeds: &[&[u8]] = &[b"ins_auth", &market_bytes, &ins_bump];
        if draw > 0 {
            token::transfer_checked(
                CpiContext::new_with_signer(
                    self.token_program.address(),
                    TransferChecked {
                        from: self.insurance_vault.try_to_cpi_handle_mut()?,
                        to: vault.try_to_cpi_handle_mut()?,
                        mint: self.mint.to_cpi_handle(),
                        authority: self.insurance_authority.to_cpi_handle(),
                    },
                    &[ins_seeds],
                ),
                draw,
                6,
            )?;
        }
        self.verify_vaults(vault, drawn)?;
        if refund > 0 {
            let domain_id = domain.id.to_le_bytes();
            let vault_bump = [domain.signer_bump];
            let vault_seeds: &[&[u8]] = &[b"vault_auth", &domain_id, &[0, 0], &vault_bump];
            token::transfer_checked(
                CpiContext::new_with_signer(
                    self.token_program.address(),
                    TransferChecked {
                        from: vault.try_to_cpi_handle_mut()?,
                        to: self.insurance_vault.try_to_cpi_handle_mut()?,
                        mint: self.mint.to_cpi_handle(),
                        authority: self.vault_authority.to_cpi_handle(),
                    },
                    &[vault_seeds],
                ),
                refund,
                6,
            )?;
            self.verify_vaults(vault, after)?;
        }

        self.insurance.funded =
            u64::try_from(after.insurance_funded).map_err(|_| Fault::Backing)?;
        advance(&mut self.insurance.sequence)?;
        advance(&mut self.journal.sequence)?;
        self.journal.funding_epoch = after.budget.funding_epoch;
        self.journal.gross_drawn =
            u64::try_from(after.budget.drawn_atoms).map_err(|_| Fault::Arithmetic)?;
        self.journal.refund_units =
            u128::try_from(after.refund_units).map_err(|_| Fault::Arithmetic)?;
        self.journal.drawn_total = self
            .journal
            .drawn_total
            .checked_add(u128::from(draw))
            .ok_or(Fault::Arithmetic)?;
        self.journal.refunded_total = self
            .journal
            .refunded_total
            .checked_add(u128::from(refund))
            .ok_or(Fault::Arithmetic)?;
        self.journal.written_off_units = self
            .journal
            .written_off_units
            .checked_add(u128::try_from(face).map_err(|_| Fault::Arithmetic)?)
            .ok_or(Fault::Arithmetic)?;
        Ok(InsuranceMovement { draw, refund })
    }
}

#[inline(never)]
pub(crate) fn insure(
    ctx: &mut Context<InsureFlatDefault>,
    epoch: u64,
    generation: u64,
    record_sequence: u64,
) -> Result<()> {
    #[cfg(feature = "local-recovery-shadow")]
    let mut extras = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    require!(
        a.risk.default_epoch == epoch
            && a.risk.accepts_evidence_revision(a.evidence.policy_revision),
        Fault::DefaultEpoch
    );
    require!(
        a.position.core.generation == generation && a.record.sequence == record_sequence,
        Fault::StaleMembership
    );
    require!(
        a.position.core.q == 0
            && a.position.funded_units()? == 0
            && a.position.core.reservations == 0,
        Fault::Obligation
    );
    let position = a.position.core.financial()?;
    require!(
        a.record
            .checked_old(contribution(position, 0, 0)?, &a.layout)?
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
    let mut fund = InsuranceAccounts {
        insurance: &mut a.insurance,
        journal: &mut a.journal,
        mint: &a.mint,
        insurance_authority: &a.insurance_authority,
        insurance_vault: &mut a.insurance_vault,
        vault_authority: &a.vault_authority,
        token_program: &a.token_program,
    };
    let prior = fund.balances(
        a.market.id,
        a.ledger.shard,
        &a.vault,
        a.settlement.pool_subatoms,
    )?;
    let allocated = a.ledger.allocated()?;
    require!(a.vault.amount() >= allocated, Fault::Backing);
    let (reserve, drawn, _) = InsuranceReservation::draw(id, prior, face, a.risk.funding_epoch)
        .map_err(|_| Fault::InsuranceLimit)?;
    let (_, after, _) = reserve.settle(debt, drawn).map_err(|_| Fault::Backing)?;
    let InsuranceMovement { draw, refund } = fund.transfer(
        &a.domain,
        &mut a.vault,
        prior,
        drawn,
        after,
        writeoff.claims,
    )?;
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
    a.settlement.pool_subatoms =
        u128::try_from(after.available_units).map_err(|_| Fault::Backing)?;
    #[cfg(feature = "local-recovery-shadow")]
    let previous = a.position.core;
    a.position.core.apply(empty)?;
    #[cfg(feature = "local-recovery-shadow")]
    {
        let ip = &a.position;
        shadow::track(
            &mut extras, &a.layout, *ip.address(),
            (&previous, ip.fraction()), (&ip.core, ip.fraction()), false,
        )?;
        extras.finish()?;
    }
    advance(&mut a.record.sequence)?;
    advance(&mut a.margin.sequence)?;
    advance(&mut a.settlement.sequence)?;
    advance(&mut a.ledger.sequence)?;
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
