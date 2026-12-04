//! Bounded, all-flat clearing experiment. An unsupported book remains in recovery.
use super::*;

#[cfg(feature = "research-gpr")]
const PILOT_MEMBERS: usize = 8;
#[cfg(feature = "research-gpr")]
const ATOM: u128 = rivalt_v03_core::SCALE as u128;

#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, IdlType, Clone, Copy)]
pub struct GprMember {
    pub owner: Address,
    pub margin: Address,
    pub position: Address,
    pub kind: u8,
    pub pending_epoch: u64,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct GprRegistry {
    pub market: Address,
    #[max_len(8)]
    pub members: Vec<GprMember>,
}

#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, IdlType, Clone, Copy)]
pub struct GprAward {
    pub owner: Address,
    pub position: Address,
    pub face_atoms: u64,
    pub award_atoms: u64,
    pub paid: bool,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct FlatGeneration {
    pub market: Address,
    pub epoch: u64,
    pub gross_atoms: u64,
    pub reserved_atoms: u64,
    pub remaining_atoms: u64,
    pub written_off_atoms: u64,
    #[max_len(8)]
    pub awards: Vec<GprAward>,
}

#[derive(Accounts)]
pub struct InitializeGprRegistry {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=payer,space=8+GprRegistry::INIT_SPACE,seeds=[b"gpr_registry",market.address().as_ref()],bump)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    pub system_program: Program<System>,
}

#[cfg(feature = "research-gpr")]
pub(crate) fn initialize(ctx: &mut Context<InitializeGprRegistry>) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    ctx.accounts.registry.market = *ctx.accounts.market.address();
    Ok(())
}

#[cfg(feature = "research-gpr")]
pub(crate) fn enroll(
    market: &BorshAccount<Market>,
    owner: Address,
    margin: Address,
    position: Address,
    kind: u8,
    views: Vec<AccountView>,
) -> Result<()> {
    let mut a = Accounts::new(views)?;
    let i = a.lookup(
        key(&[b"gpr_registry", market.address().as_ref()]),
        true,
        Fault::IncompletePortfolio,
    )?;
    a.finish()?;
    let mut registry: GprRegistry = a.read(i)?;
    require!(registry.market == *market.address(), Fault::Market);
    require!(registry.members.len() < PILOT_MEMBERS, Fault::Capacity);
    require!(
        !registry.members.iter().any(|r| r.position == position),
        Fault::Alias
    );
    registry.members.push(GprMember {
        owner,
        margin,
        position,
        kind,
        pending_epoch: 0,
    });
    a.write(i, &registry)
}

/// A flat source must materialize its historical value before opening new risk.
/// Other isolated sources can trade while that reserve remains outstanding.
#[cfg(feature = "research-gpr")]
pub(super) fn check_source(
    rows: &mut Accounts,
    market: &BorshAccount<Market>,
    position: Address,
) -> Result<()> {
    let i = rows.witness(
        key(&[b"gpr_registry", market.address().as_ref()]),
        Fault::IncompletePortfolio,
    )?;
    let registry: GprRegistry = rows.read(i)?;
    require!(registry.market == *market.address(), Fault::Market);
    let member = registry
        .members
        .iter()
        .find(|r| r.position == position)
        .ok_or(Fault::IncompletePortfolio)?;
    require!(member.pending_epoch == 0, Fault::Obligation);
    Ok(())
}

#[derive(Accounts)]
#[instruction(epoch:u64)]
pub struct SealFlatGeneration {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,has_one=domain,constraint=risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==epoch @ Fault::DefaultEpoch)]
    pub evidence: BorshAccount<DefaultCase>,
    #[account(seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=market,has_one=domain,constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: BorshAccount<InsuranceJournal>,
    #[account(mut,seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,has_one=domain,constraint=settlement.version==VERSION && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: BorshAccount<SettlementShard>,
    #[account(seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
    #[account(mut,seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(init,payer=payer,space=8+FlatGeneration::INIT_SPACE,seeds=[b"gpr_gen",market.address().as_ref(),&epoch.to_le_bytes()],bump)]
    pub generation: Box<BorshAccount<FlatGeneration>>,
    pub system_program: Program<System>,
}

#[cfg(feature = "research-gpr")]
pub(super) fn flat_source(
    rows: &mut Accounts,
    member: &GprMember,
    market_id: u32,
    writable: bool,
) -> Result<(usize, Isolated)> {
    let i = rows.lookup(member.position, writable, Fault::IncompletePortfolio)?;
    let pos: Isolated = rows.read(i)?;
    require!(
        pos.version == VERSION
            && pos.margin == member.margin
            && pos.core.market == market_id
            && member.position
                == key(&[
                    b"iso",
                    member.margin.as_ref(),
                    &market_id.to_le_bytes(),
                    &pos.sub_id.to_le_bytes()
                ]),
        Fault::Version
    );
    pos.core.financial()?;
    require!(
        pos.core.q == 0
            && pos.core.basis == 0
            && pos.core.checkpoint == 0
            && !pos.core.has_orders()
            && pos.core.reservations == 0
            && pos.core.funding == 0,
        Fault::Obligation
    );
    Ok((i, pos))
}

#[cfg(feature = "research-gpr")]
pub(super) fn whole(units: u128) -> Result<u64> {
    require!(units % ATOM == 0, Fault::Profile);
    u64::try_from(units / ATOM).map_err(|_| Fault::Arithmetic.into())
}

#[cfg(feature = "research-gpr")]
#[event]
pub struct GprFlatSealed {
    pub market: Address,
    pub epoch: u64,
    pub gross_atoms: u64,
    pub reserved_atoms: u64,
    pub written_off_atoms: u64,
    pub debtor: Address,
    pub awards: Vec<GprAward>,
    pub source_sequence: u64,
    pub funding_epoch: u64,
    pub price: i128,
    pub index: i128,
}

#[cfg(feature = "research-gpr")]
pub(crate) fn seal(ctx: &mut Context<SealFlatGeneration>, epoch: u64) -> Result<()> {
    let mut rows = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    require!(
        a.risk.settlement_status == 2
            && a.risk.has_isolated_default()
            && a.risk.cross_holds == 0
            && a.risk.default_epoch == epoch
            && a.risk.accepts_evidence_revision(a.evidence.policy_revision),
        Fault::DefaultEpoch
    );
    let snapshot = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    // This first trial admits only a governance-configured zero draw budget.
    require!(
        a.journal.limit_atoms == 0 && a.journal.gross_drawn == 0 && a.journal.refund_units == 0,
        Fault::Profile
    );
    let reserve = whole(a.settlement.pool_subatoms)?;
    require!(reserve <= a.ledger.settlement_atoms, Fault::Backing);
    let debtor_generation = a.evidence.generation;
    #[cfg(feature = "research-gpr-mark")]
    let debtor_generation = if a.evidence.q != 0 {
        let target = key(&[b"gpr_mark_pair", a.evidence.address().as_ref()]);
        let i = rows.witness(target, Fault::DefaultEvidenceRequired)?;
        let resolution: MarkResolution = rows.read(i)?;
        require!(
            resolution.evidence == *a.evidence.address()
                && resolution.source == a.evidence.position
                && resolution.residual == a.evidence.deficit,
            Fault::NoVerifiedDeficit
        );
        resolution.closed_generation
    } else {
        debtor_generation
    };
    let mut gross = 0u64;
    let mut writeoff = 0u64;
    #[cfg(feature = "research-gpr-census")]
    let census = super::gpr_scan::for_seal(&mut rows, a, epoch, &snapshot)?;
    #[cfg(feature = "research-gpr-census")]
    let mut digest = [0u8; 32];
    let gen = &mut a.generation;
    for member in &mut a.registry.members {
        let (i, mut pos) = flat_source(&mut rows, member, a.market.id, true)?;
        #[cfg(feature = "research-gpr-census")]
        {
            digest = super::gpr_scan::extend(&digest, member, &rows.views[i])?;
        }
        let signed = pos.core.trading;
        let face = whole(signed.unsigned_abs())?;
        if signed < 0 {
            require!(
                member.position == a.evidence.position
                    && pos.core.generation == debtor_generation
                    && signed.checked_neg() == Some(a.evidence.deficit)
                    && pos.funded_units()? == 0
                    && pos.closed == 0,
                Fault::NoVerifiedDeficit
            );
            writeoff = face;
        } else if signed > 0 {
            require!(member.kind == 0 && pos.closed == 0, Fault::Profile);
            require!(member.pending_epoch == 0, Fault::Obligation);
            member.pending_epoch = epoch;
            gross = gross.checked_add(face).ok_or(Fault::Arithmetic)?;
            gen.awards.push(GprAward {
                owner: member.owner,
                position: member.position,
                face_atoms: face,
                award_atoms: 0,
                paid: false,
            });
        }
        pos.core.trading = 0;
        advance(&mut pos.core.generation)?;
        rows.write(i, &pos)?;
    }
    rows.finish()?;
    #[cfg(feature = "research-gpr-census")]
    require!(
        digest == census.digest && gross == census.credits && writeoff == census.debts,
        Fault::StaleMembership
    );
    require!(
        writeoff > 0 && reserve.checked_add(writeoff) == Some(gross),
        Fault::Backing
    );
    let mut allocated = 0u64;
    for award in &mut gen.awards {
        let product = u128::from(award.face_atoms) * u128::from(reserve);
        // Exact whole-atom shares compose across accounts of one owner without rounding.
        require!(product % u128::from(gross) == 0, Fault::Profile);
        award.award_atoms =
            u64::try_from(product / u128::from(gross)).map_err(|_| Fault::Arithmetic)?;
        allocated = allocated
            .checked_add(award.award_atoms)
            .ok_or(Fault::Arithmetic)?;
    }
    require!(allocated == reserve, Fault::Backing);
    gen.market = *a.market.address();
    gen.epoch = epoch;
    gen.gross_atoms = gross;
    gen.reserved_atoms = reserve;
    gen.remaining_atoms = reserve;
    gen.written_off_atoms = writeoff;
    a.settlement.pool_subatoms = 0;
    advance(&mut a.settlement.sequence)?;
    a.risk.settlement_status = 0;
    a.risk.isolated_default = false;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    emit!(GprFlatSealed {
        market: gen.market,
        epoch,
        gross_atoms: gross,
        reserved_atoms: reserve,
        written_off_atoms: writeoff,
        debtor: a.evidence.position,
        awards: gen.awards.clone(),
        source_sequence: a.risk.source_sequence,
        funding_epoch: a.risk.funding_epoch,
        price: snapshot.price,
        index: snapshot.index
    });
    Ok(())
}

#[derive(Accounts)]
pub struct RedeemFlatGeneration {
    pub owner: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(mut,seeds=[b"gpr_gen",market.address().as_ref(),&generation.epoch.to_le_bytes()],bump,has_one=market)]
    pub generation: Box<BorshAccount<FlatGeneration>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&destination.id.to_le_bytes()],bump=destination.bump,has_one=domain,has_one=owner,
        constraint=destination.version==VERSION && destination.mode==0 && destination.kind==0 && destination.home_shard==0 && destination.clear() @ Fault::Mode)]
    pub destination: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",position.margin.as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,constraint=position.version==VERSION && position.core.market==market.id && position.core.clear() @ Fault::Obligation)]
    pub position: BorshAccount<Isolated>,
}

#[cfg(feature = "research-gpr")]
#[event]
pub struct GprFlatRedeemed {
    pub market: Address,
    pub epoch: u64,
    pub owner: Address,
    pub source: Address,
    pub destination: Address,
    pub paid_atoms: u64,
    pub remaining_atoms: u64,
}

#[cfg(feature = "research-gpr")]
pub(crate) fn redeem(ctx: &mut Context<RedeemFlatGeneration>) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    let a = &mut ctx.accounts;
    let gen = &mut a.generation;
    let epoch = gen.epoch;
    let award = gen
        .awards
        .iter_mut()
        .find(|r| r.position == *a.position.address())
        .ok_or(Fault::Obligation)?;
    require!(award.owner == *a.owner.address(), Fault::Authority);
    require!(!award.paid, Fault::Obligation);
    let member = a
        .registry
        .members
        .iter_mut()
        .find(|r| r.position == award.position)
        .ok_or(Fault::IncompletePortfolio)?;
    require!(member.pending_epoch == epoch, Fault::DefaultEpoch);
    member.pending_epoch = 0;
    let paid = award.award_atoms;
    award.paid = true;
    let custody = a.ledger.allocated()?;
    gen.remaining_atoms = gen
        .remaining_atoms
        .checked_sub(paid)
        .ok_or(Fault::Backing)?;
    a.ledger.settlement_atoms = a
        .ledger
        .settlement_atoms
        .checked_sub(paid)
        .ok_or(Fault::Backing)?;
    a.ledger.active_atoms = a
        .ledger
        .active_atoms
        .checked_add(paid)
        .ok_or(Fault::Arithmetic)?;
    a.destination.cash = a
        .destination
        .cash
        .checked_add(paid)
        .ok_or(Fault::Arithmetic)?;
    require!(a.ledger.allocated()? == custody, Fault::Backing);
    advance(&mut a.ledger.sequence)?;
    advance(&mut a.destination.sequence)?;
    emit!(GprFlatRedeemed {
        market: gen.market,
        epoch: gen.epoch,
        owner: *a.owner.address(),
        source: *a.position.address(),
        destination: *a.destination.address(),
        paid_atoms: paid,
        remaining_atoms: gen.remaining_atoms
    });
    Ok(())
}
