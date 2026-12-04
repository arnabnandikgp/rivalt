//! Provisional read-only pages for the all-flat trial. Seal revalidates every
//! row under one atomic lock set. A completed scan alone cannot move funds.
use super::*;

#[account(borsh)]
#[derive(InitSpace)]
pub struct FlatCensus {
    pub sponsor: Address,
    pub market: Address,
    pub epoch: u64,
    pub config_revision: u64,
    pub settlement_sequence: u64,
    pub members: u8,
    pub next: u8,
    pub credits: u64,
    pub debts: u64,
    pub digest: [u8; 32],
    pub policy_revision: u64,
    pub funding_epoch: u64,
    pub price: i128,
    pub index: i128,
}

#[derive(Accounts)]
#[instruction(epoch:u64)]
pub struct BeginFlatCensus {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.domain==market.domain && risk.market_id==market.id && risk.settlement_status==2 && risk.default_epoch==epoch @ Fault::DefaultEpoch)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,constraint=settlement.version==VERSION && settlement.domain==market.domain && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: BorshAccount<SettlementShard>,
    #[account(init,payer=sponsor,space=8+FlatCensus::INIT_SPACE,seeds=[b"gpr_scan",market.address().as_ref(),&epoch.to_le_bytes(),sponsor.address().as_ref()],bump)]
    pub census: BorshAccount<FlatCensus>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct VisitFlatCensus {
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
    #[account(mut,has_one=market,seeds=[b"gpr_scan",market.address().as_ref(),&census.epoch.to_le_bytes(),census.sponsor.as_ref()],bump)]
    pub census: BorshAccount<FlatCensus>,
}

#[derive(Accounts)]
pub struct CloseFlatCensus {
    #[account(mut)]
    pub sponsor: Signer,
    #[account(mut,close=sponsor,has_one=sponsor)]
    pub census: BorshAccount<FlatCensus>,
}

#[cfg(feature = "research-gpr-census")]
pub(crate) fn begin(ctx: &mut Context<BeginFlatCensus>, epoch: u64) -> Result<()> {
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    let a = &mut ctx.accounts;
    let census = &mut a.census;
    census.sponsor = *a.sponsor.address();
    census.market = *a.market.address();
    census.epoch = epoch;
    let snapshot = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    census.config_revision = a.market_state.revision;
    census.policy_revision = a.risk.risk_policy_version;
    census.funding_epoch = a.risk.funding_epoch;
    census.price = snapshot.price;
    census.index = snapshot.index;
    census.settlement_sequence = a.settlement.sequence;
    census.members = u8::try_from(a.registry.members.len()).map_err(|_| Fault::Capacity)?;
    require!(census.members > 0, Fault::IncompletePortfolio);
    Ok(())
}

#[cfg(feature = "research-gpr-census")]
pub(super) fn extend(
    previous: &[u8; 32],
    member: &GprMember,
    view: &AccountView,
) -> Result<[u8; 32]> {
    // Fixed-width identity, capital lock and outstanding generation precede the
    // entire authenticated position. Cash movements need not change its generation.
    let bytes = view.try_borrow()?;
    Ok(solana_sha256_hasher::hashv(&[
        b"rivalt/gpr/flat-census/1",
        previous,
        member.position.as_ref(),
        member.margin.as_ref(),
        member.owner.as_ref(),
        &[member.kind],
        &member.pending_epoch.to_le_bytes(),
        &bytes,
    ])
    .to_bytes())
}

#[cfg(feature = "research-gpr-census")]
pub(crate) fn visit(ctx: &mut Context<VisitFlatCensus>, first: u8) -> Result<()> {
    let mut rows = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let census = &mut a.census;
    require!(
        usize::from(census.members) == a.registry.members.len() && first == census.next,
        Fault::StaleMembership
    );
    // Two rows per page exercises multiple signed commits even in the bounded five-source book.
    let n = rows.views.len();
    require!((1..=2).contains(&n), Fault::Capacity);
    let start = usize::from(first);
    let range = a
        .registry
        .members
        .get(start..start + n)
        .ok_or(Fault::IncompletePortfolio)?;
    for (offset, member) in range.iter().enumerate() {
        require!(
            *rows.views[offset].address() == member.position,
            Fault::IncompletePortfolio
        );
        let (i, pos) = gpr::flat_source(&mut rows, member, a.market.id, false)?;
        let trading = pos.core.trading;
        let amount = gpr::whole(trading.unsigned_abs())?;
        let total = if trading < 0 {
            &mut census.debts
        } else {
            &mut census.credits
        };
        *total = total.checked_add(amount).ok_or(Fault::Arithmetic)?;
        census.digest = extend(&census.digest, member, &rows.views[i])?;
    }
    rows.finish()?;
    census.next = u8::try_from(start + n).map_err(|_| Fault::Capacity)?;
    Ok(())
}

#[cfg(feature = "research-gpr-census")]
pub(super) fn for_seal(
    rows: &mut Accounts,
    a: &SealFlatGeneration,
    epoch: u64,
    snapshot: &Snapshot,
) -> Result<FlatCensus> {
    let address = key(&[
        b"gpr_scan",
        a.market.address().as_ref(),
        &epoch.to_le_bytes(),
        a.payer.address().as_ref(),
    ]);
    let i = rows.lookup(address, false, Fault::IncompletePortfolio)?;
    let scan: FlatCensus = rows.read(i)?;
    require!(
        scan.market == *a.market.address()
            && scan.sponsor == *a.payer.address()
            && scan.epoch == epoch,
        Fault::DefaultEpoch
    );
    require!(
        scan.next == scan.members && usize::from(scan.members) == a.registry.members.len(),
        Fault::IncompletePortfolio
    );
    require!(
        scan.config_revision == a.market_state.revision
            && scan.policy_revision == a.risk.risk_policy_version
            && scan.funding_epoch == a.risk.funding_epoch
            && scan.price == snapshot.price
            && scan.index == snapshot.index
            && scan.settlement_sequence == a.settlement.sequence,
        Fault::StaleMembership
    );
    Ok(scan)
}
