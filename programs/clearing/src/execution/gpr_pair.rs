//! Bounded guardian-signed common-mark reduction for a fresh isolated research market.
use super::*;

#[account(borsh)]
#[derive(InitSpace)]
pub struct MarkResolution {
    pub evidence: Address,
    pub source: Address,
    pub opposite: Address,
    pub closed_generation: u64,
    pub residual: i128,
}

#[derive(Accounts)]
pub struct CloseGprMarkPair {
    #[account(mut)]
    pub guardian: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION && market.cross_eligible==2 @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[adl::GUARDIAN],guardian.address().as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION && role.tag==adl::GUARDIAN && role.market==market.id && role.key==*guardian.address() && role.enabled==1 @ Fault::Authority)]
    pub role: Box<BorshAccount<Role>>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,
        constraint=risk.version==VERSION && risk.market_id==market.id && risk.settlement_status==2 @ Fault::DefaultRestricted)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&risk.default_epoch.to_le_bytes()],bump=evidence.bump,has_one=domain,
        constraint=evidence.version==VERSION && evidence.market==market.id && evidence.epoch==risk.default_epoch && risk.accepts_evidence_revision(evidence.policy_revision) @ Fault::DefaultEpoch)]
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
    #[account(seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=market,has_one=domain,constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: BorshAccount<InsuranceJournal>,
    #[account(seeds=[b"gpr_registry",market.address().as_ref()],bump,has_one=market)]
    pub registry: Box<BorshAccount<GprRegistry>>,

    #[account(init,payer=guardian,space=8+MarkResolution::INIT_SPACE,seeds=[b"gpr_mark_pair",evidence.address().as_ref()],bump)]
    pub resolution: Box<BorshAccount<MarkResolution>>,
    pub system_program: Program<System>,
}

#[cfg(feature = "research-gpr-mark")]
#[event]
pub struct GprMarkPairClosed {
    pub evidence: Address,
    pub source: Address,
    pub opposite: Address,
    pub ordinal: u8,
    pub lots: u64,
    pub price: i128,
    pub index: i128,
    pub notional: i128,
    pub opposite_open_profit: i128,
    pub residual: i128,
}

#[cfg(feature = "research-gpr-mark")]
pub(super) fn health(ip: &Isolated, snap: Snapshot) -> Result<rivalt_v03_core::risk::Health> {
    rivalt_v03_core::risk::portfolio_funded(
        ip.funded_units()?,
        0,
        &[(ip.core.market, ip.core.financial()?, snap)],
    )
    .map_err(|_| Fault::Arithmetic.into())
}

#[cfg(feature = "research-gpr-mark")]
pub(super) fn healthy_nonlosing(ip: &Isolated, snap: Snapshot) -> Result<bool> {
    Ok(ip.closed == 0
        && ip
            .core
            .financial()?
            .open(snap.price)
            .map_err(|_| Fault::Arithmetic)?
            >= 0
        && health(ip, snap)?.surplus_bps > 0)
}

#[cfg(feature = "research-gpr-mark")]
fn eligible(ip: &Isolated, source_q: i64, snap: Snapshot) -> Result<bool> {
    Ok(i128::from(ip.core.q) == -i128::from(source_q) && healthy_nonlosing(ip, snap)?)
}

#[cfg(feature = "research-gpr-mark")]
fn select_eligible(a: &CloseGprMarkPair, rows: &mut Accounts, snap: Snapshot) -> Result<u8> {
    let src = *a.position.address();
    let opposite = *a.opposite_position.address();
    let mut chosen = None;
    let mut found_source = false;
    for (ordinal, member) in a.registry.members.iter().enumerate() {
        // This trial admits markets with no registered backstop and books without
        // orders. An unsupported source cannot silently make a later row win.
        require!(member.kind <= 1, Fault::OrdinaryTakeoverAvailable);
        let owned;
        let pos: &Isolated = if member.position == src {
            require!(
                member.owner == a.margin.owner && member.kind == a.margin.kind,
                Fault::MakerBinding
            );
            found_source = true;
            &a.position
        } else if member.position == opposite {
            require!(
                member.owner == a.opposite.owner && member.kind == a.opposite.kind,
                Fault::MakerBinding
            );
            &a.opposite_position
        } else {
            let i = rows.witness(member.position, Fault::IncompletePortfolio)?;
            owned = rows.read::<Isolated>(i)?;
            &owned
        };
        require!(
            pos.version == VERSION
                && pos.core.market == a.market.id
                && pos.margin == member.margin
                && member.position
                    == key(&[
                        b"iso",
                        pos.margin.as_ref(),
                        &a.market.id.to_le_bytes(),
                        &pos.sub_id.to_le_bytes()
                    ]),
            Fault::Version
        );
        require!(
            !pos.core.has_orders() && pos.core.reservations == 0 && member.pending_epoch == 0,
            Fault::Obligation
        );
        let compare_profit = cfg!(feature = "research-gpr-profit-comparator");
        if member.margin != *a.margin.address()
            && (chosen.is_none() || compare_profit)
            && eligible(pos, a.position.core.q, snap)?
        {
            let score = if compare_profit {
                pos.core
                    .financial()?
                    .open(snap.price)
                    .map_err(|_| Fault::Arithmetic)?
            } else {
                0
            };
            if chosen.is_none_or(|(_, _, best)| score > best) {
                chosen = Some((
                    member.position,
                    u8::try_from(ordinal).map_err(|_| Fault::Capacity)?,
                    score,
                ));
            }
        }
    }
    require!(found_source, Fault::IncompletePortfolio);
    let (address, ordinal, _) = chosen.ok_or(Fault::IneligibleAdlPair)?;
    require!(address == opposite, Fault::IneligibleAdlPair);
    Ok(ordinal)
}

#[cfg(feature = "research-gpr-mark")]
#[inline(never)]
pub(crate) fn close_pair(
    ctx: &mut Context<CloseGprMarkPair>,
    observation: u64,
    guard: AdlPairGuard,
) -> Result<()> {
    let mut rows = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    require!(now.time < a.role.expiry, Fault::Authority);
    require!(
        a.risk.has_isolated_default()
            && a.risk.cross_holds == 0
            && a.risk.source_sequence == observation
            && a.evidence.q != 0
            && a.evidence.generation == a.position.core.generation
            && a.position.core.q == a.evidence.q,
        Fault::DefaultEpoch
    );
    require!(
        a.record.sequence == guard.source_sequence
            && a.opposite_record.sequence == guard.opposite_sequence
            && a.opposite_position.core.generation == guard.opposite_generation,
        Fault::StaleMembership
    );
    require!(
        a.position.address() != a.opposite_position.address()
            && a.margin.address() != a.opposite.address(),
        Fault::Alias
    );
    require!(
        a.journal.limit_atoms == 0 && a.journal.gross_drawn == 0 && a.journal.refund_units == 0,
        Fault::InsuranceLimit
    );
    let snap = a.risk.current_snapshot(now, a.market_state.revision)?;
    let equity = health(&a.position, snap)?.equity;
    require!(
        equity < 0 && equity.checked_neg() == Some(a.evidence.deficit),
        Fault::NoVerifiedDeficit
    );
    let ordinal = select_eligible(a, &mut rows, snap)?;
    for (root, pos, record) in [
        (&a.margin, &a.position, &a.record),
        (&a.opposite, &a.opposite_position, &a.opposite_record),
    ] {
        require!(root.reserved == 0, Fault::Obligation);
        if root.kind == 1 {
            takeover::verify_commitment(root, pos, a.market.id, &mut rows)?;
        }
        old_membership(&mut rows, &a.layout, record, pos)?;
    }
    let left = a.position.core.financial()?;
    let right = a.opposite_position.core.financial()?;
    let opposite_open_profit = right.open(snap.price).map_err(|_| Fault::Arithmetic)?;
    let left_flat = left
        .fill(-left.q, snap.price, snap.index)
        .map_err(|_| Fault::Arithmetic)?;
    let right_flat = right
        .fill(-right.q, snap.price, snap.index)
        .map_err(|_| Fault::Arithmetic)?;
    // No collection in this operation. The separate authorized loss collection
    // and proportional recovery transitions retain sole control of funded cash.
    let moves = [
        (
            0,
            Movement::plan(
                &mut rows,
                &a.layout,
                &a.record,
                &a.position,
                left_flat,
                a.position.cash,
            )?,
        ),
        (
            1,
            Movement::plan(
                &mut rows,
                &a.layout,
                &a.opposite_record,
                &a.opposite_position,
                right_flat,
                a.opposite_position.cash,
            )?,
        ),
    ];
    rows.finish()?;
    let locations = apply_movements(&mut rows, &a.layout, &moves)?;
    a.record.set_location(locations[0]);
    a.opposite_record.set_location(locations[1]);
    a.position.core.apply(left_flat)?;
    a.opposite_position.core.apply(right_flat)?;
    for record in [&mut a.record, &mut a.opposite_record] {
        advance(&mut record.sequence)?;
        advance(&mut record.order_nonce)?;
    }
    advance(&mut a.margin.sequence)?;
    advance(&mut a.opposite.sequence)?;
    let link = &mut a.resolution;
    link.evidence = *a.evidence.address();
    link.source = *a.position.address();
    link.opposite = *a.opposite_position.address();
    link.closed_generation = a.position.core.generation;
    link.residual = a.evidence.deficit;
    emit!(GprMarkPairClosed {
        evidence: link.evidence,
        source: link.source,
        opposite: link.opposite,
        ordinal,
        lots: a.evidence.q.unsigned_abs(),
        price: snap.price,
        index: snap.index,
        notional: left
            .q
            .abs()
            .checked_mul(snap.price)
            .ok_or(Fault::Arithmetic)?,
        opposite_open_profit,
        residual: link.residual,
    });
    Ok(())
}
