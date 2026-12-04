//! Read-only whole-lot exposure plan for a bounded, fresh isolated market.
use super::*;

#[derive(Accounts)]
pub struct PreviewGprProportional {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Profile)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,constraint=risk.version==VERSION && risk.domain==market.domain && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",market.domain.as_ref(),&market.id.to_le_bytes(),&risk.default_epoch.to_le_bytes()],bump=evidence.bump,constraint=evidence.version==VERSION && evidence.domain==market.domain && evidence.market==market.id && evidence.epoch==risk.default_epoch @ Fault::DefaultEpoch)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump,has_one=market,has_one=domain,constraint=journal.version==VERSION && journal.shard==0 && journal.limit_atoms==0 && journal.gross_drawn==0 && journal.refund_units==0 @ Fault::InsuranceLimit)]
    pub journal: BorshAccount<InsuranceJournal>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,
}

#[cfg(feature = "research-gpr-preview")]
#[event]
pub struct GprProportionalPreview {
    pub evidence: Address,
    pub observation: u64,
    pub required: u64,
    pub eligible: u64,
    pub fallback: bool,
    pub closed: Vec<u64>,
}

#[cfg(feature = "research-gpr-preview")]
pub(crate) fn preview(ctx: &mut Context<PreviewGprProportional>, observation: u64) -> Result<()> {
    let mut rows = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &ctx.accounts;
    require!(
        a.risk.settlement_status == 2
            && a.risk.has_isolated_default()
            && a.risk.cross_holds == 0
            && a.risk.accepts_evidence_revision(a.evidence.policy_revision)
            && a.risk.source_sequence == observation
            && a.evidence.q != 0,
        Fault::DefaultEpoch
    );
    let snap = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    let mut sizes = Vec::with_capacity(a.registry.members.len());
    let source_margin = a
        .registry
        .members
        .iter()
        .find(|m| m.position == a.evidence.position)
        .ok_or(Fault::IncompletePortfolio)?
        .margin;
    let mut eligible = 0u64;
    for member in &a.registry.members {
        require!(
            member.kind <= 1 && member.pending_epoch == 0,
            Fault::Profile
        );
        let i = rows.lookup(member.position, false, Fault::IncompletePortfolio)?;
        let pos: Isolated = rows.read(i)?;
        require!(
            pos.version == VERSION
                && pos.core.market == a.market.id
                && pos.margin == member.margin
                && member.position
                    == key(&[
                        b"iso",
                        member.margin.as_ref(),
                        &a.market.id.to_le_bytes(),
                        &pos.sub_id.to_le_bytes()
                    ]),
            Fault::Version
        );
        require!(
            !pos.core.has_orders() && pos.core.reservations == 0,
            Fault::Obligation
        );
        let size = if member.position == a.evidence.position {
            let equity = super::gpr_pair::health(&pos, snap)?.equity;
            require!(
                pos.closed == 0
                    && pos.core.generation == a.evidence.generation
                    && pos.core.q == a.evidence.q
                    && equity < 0
                    && equity.checked_neg() == Some(a.evidence.deficit),
                Fault::NoVerifiedDeficit
            );
            0
        } else if member.margin != source_margin
            && pos.core.q.signum() == -a.evidence.q.signum()
            && super::gpr_pair::healthy_nonlosing(&pos, snap)?
        {
            pos.core.q.unsigned_abs()
        } else {
            0
        };
        sizes.push(size);
        eligible = eligible.checked_add(size).ok_or(Fault::Arithmetic)?;
    }
    rows.finish()?;
    let required = a.evidence.q.unsigned_abs();
    let fallback = required > eligible;
    let mut closed = vec![0u64; sizes.len()];
    if !fallback {
        let mut rank = Vec::with_capacity(sizes.len());
        let mut spare = required;
        for (ordinal, size) in sizes.into_iter().enumerate() {
            let product = u128::from(size) * u128::from(required);
            closed[ordinal] = (product / u128::from(eligible)) as u64;
            spare = spare
                .checked_sub(closed[ordinal])
                .ok_or(Fault::Arithmetic)?;
            let remainder = (product % u128::from(eligible)) as u64;
            if remainder > 0 {
                rank.push((core::cmp::Reverse(remainder), ordinal));
            }
        }
        // At most eight registry entries in this signed research profile.
        require!(spare <= rank.len() as u64, Fault::Arithmetic);
        if spare != 0 {
            rank.sort_unstable();
            for (_, ordinal) in rank.into_iter().take(spare as usize) {
                closed[ordinal] += 1;
            }
        }
    }
    emit!(GprProportionalPreview {
        evidence: *a.evidence.address(),
        observation,
        required,
        eligible,
        fallback,
        closed
    });
    Ok(())
}
