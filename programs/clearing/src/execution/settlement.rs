use super::*;
use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};

#[derive(Accounts)]
#[instruction(epoch:u64)]
pub struct RecordDefault {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status>=2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: BorshAccount<Isolated>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
    #[account(init,payer=payer,space=8+DefaultCase::INIT_SPACE,seeds=[b"default_case",domain.address().as_ref(),&market.id.to_le_bytes(),&epoch.to_le_bytes()],bump)]
    pub evidence: BorshAccount<DefaultCase>,
    pub system_program: Program<System>,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct DefaultCase {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: u32,
    pub epoch: u64,
    pub policy_revision: u64,
    pub position: Address,
    pub generation: u64,
    pub record_sequence: u64,
    pub source_sequence: u64,
    pub funding_epoch: u64,
    pub observed_slot: u64,
    pub price: i128,
    pub funding_index: i128,
    pub q: i64,
    pub cash: u64,
    pub deficit: i128,
}
#[event]
pub struct DefaultRecorded {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub evidence: Address,
    pub position: Address,
    pub epoch: u64,
    pub policy_revision: u64,
    pub risk_sequence: u64,
    pub deficit: i128,
}

pub(crate) fn record(ctx: &mut Context<RecordDefault>, epoch: u64) -> Result<()> {
    let mut remaining = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let now = orders::now()?;
    require!(!c.risk.has_isolated_default(), Fault::DefaultRestricted);
    let market = c.risk.current_snapshot(now, c.market_state.revision)?;
    let financial = c.position.core.financial()?;
    let contribution = contribution(financial, c.position.cash, c.position.fraction())?;
    if let Some(location) = c.record.checked_old(contribution, &c.layout)? {
        let view = remaining.witness(
            location.address(c.market.id, c.record.shard).0,
            Fault::MissingPreparedPage,
        )?;
        ticks::verify_member(
            &remaining.views[view],
            &c.layout,
            &c.record,
            location,
            contribution,
        )?;
    }
    remaining.finish()?;
    let policy = MarketPolicy {
        market: c.market.id,
        status: SettlementStatus::Normal,
        epoch: c.risk.default_epoch,
        revision: c.risk.risk_policy_version,
    };
    let plan = policy
        .observe_isolated_funded(c.position.funded_units()?, financial, market)
        .map_err(|e| match e {
            rivalt_v03_core::Error::NotInDefault => Fault::NoVerifiedDeficit,
            _ => Fault::Arithmetic,
        })?;
    // A cross-only hold already opened the market epoch. Its first independently
    // proven isolated case joins it without rotating outstanding claim membership.
    let (case_epoch, revision) = if c.risk.settlement_status == 0 {
        (plan.policy.epoch, plan.policy.revision)
    } else {
        require!(c.risk.settlement_status == 1, Fault::DefaultEpoch);
        (c.risk.default_epoch, c.risk.risk_policy_version)
    };
    require!(case_epoch == epoch, Fault::DefaultEpoch);
    c.risk.default_epoch = epoch;
    c.risk.risk_policy_version = revision;
    c.risk.settlement_status = 1;
    c.risk.mark_isolated_default();
    advance(&mut c.risk.sequence)?;
    let evidence = &mut c.evidence;
    evidence.version = VERSION;
    evidence.bump = ctx.bumps.evidence;
    evidence.domain = *c.domain.address();
    evidence.market = c.market.id;
    evidence.epoch = epoch;
    evidence.policy_revision = revision;
    evidence.position = *c.position.address();
    evidence.generation = c.position.core.generation;
    evidence.record_sequence = c.record.sequence;
    evidence.source_sequence = c.risk.source_sequence;
    evidence.funding_epoch = c.risk.funding_epoch;
    evidence.observed_slot = now.slot;
    evidence.price = market.price;
    evidence.funding_index = market.index;
    evidence.q = c.position.core.q;
    evidence.cash = c.position.cash;
    evidence.deficit = plan.deficit;
    emit!(DefaultRecorded {
        schema: VERSION,
        domain: evidence.domain,
        market: evidence.market,
        evidence: *evidence.address(),
        position: evidence.position,
        epoch,
        policy_revision: evidence.policy_revision,
        risk_sequence: c.risk.sequence,
        deficit: plan.deficit
    });
    Ok(())
}

#[derive(Accounts)]
pub struct ManageClaim {
    pub signer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status>=2 && market_state.status<=3 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,has_one=domain,constraint=risk.market_id==market.id @ Fault::Market)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && (margin.kind==0 || margin.mode==0) && margin.closed==0 && margin.home_shard==0 && margin.mode<=1 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"exec",record.financial.as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.cross==margin.mode @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
}

#[event]
pub struct ClaimChanged {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub financial: Address,
    pub caller: Address,
    pub sequence: u64,
    pub generation: u64,
    pub q: i64,
    pub price: i128,
    pub funding_index: i128,
    pub basis: i128,
    pub checkpoint: i128,
    pub trading: i128,
    pub funding: i128,
    pub cash: u64,
    /// Signed pool resource movement, excluding dust. The claims change has the same sign.
    pub resource_delta: i128,
    pub dust_credit: u128,
    pub shard_sequence: Option<u64>,
}

#[event]
pub struct LaneFractionChanged {
    pub schema: u8,
    pub domain: Address,
    pub position: Address,
    pub market: u32,
    pub generation: u64,
    pub before_units: u64,
    pub after_units: u64,
    pub sequence: u64,
}

#[derive(Clone, Copy)]
pub(crate) enum Action {
    Collect,
    Pay { requested: u64, minimum: u64 },
}

struct Change {
    market: u32,
    after: Position,
    cash: u64,
    resources: i128,
    dust: u128,
    shard_sequence: Option<u64>,
}

fn collect_rows(
    a: &mut Accounts,
    c: &mut ManageClaim,
    cash: u64,
    reserved: u64,
    rows: &[Row],
    fraction: &mut u64,
) -> Result<Vec<Change>> {
    let plan = if *fraction > 0 {
        require!(
            c.margin.mode == 0 && c.margin.kind != 0 && rows.len() == 1,
            Fault::Mode
        );
        let (market, position, snapshot) = rows[0];
        let (row, remainder) = rivalt_v03_core::settlement::collect_isolated_lane(
            market,
            position,
            snapshot,
            cash.into(),
            reserved.into(),
            (*fraction).into(),
        )
        .map_err(|_| Fault::Obligation)?;
        *fraction = u64::try_from(remainder).map_err(|_| Fault::Arithmetic)?;
        vec![row]
    } else {
        let (_, plan) =
            rivalt_v03_core::settlement::collect_portfolio(cash.into(), reserved.into(), rows)
                .map_err(|_| Fault::Obligation)?;
        plan
    };
    let mut balance = cash;
    let mut changes = Vec::with_capacity(plan.len());
    for row in plan {
        let paid = u64::try_from(row.atoms).map_err(|_| Fault::Arithmetic)?;
        balance = balance.checked_sub(paid).ok_or(Fault::Backing)?;
        let sequence = if row.pool_subatoms > 0 {
            Some(withdrawal::credit_collection(a, &mut c.ledger, &row)?.sequence)
        } else {
            None
        };
        changes.push(Change {
            market: row.market,
            after: row.position,
            cash: balance,
            resources: row.pool_subatoms,
            dust: u128::try_from(row.dust_subatoms).map_err(|_| Fault::Arithmetic)?,
            shard_sequence: sequence,
        });
    }
    Ok(changes)
}

#[inline(never)]
fn pay(
    a: &mut Accounts,
    c: &mut ManageClaim,
    cash: u64,
    rows: &[Row],
    requested: u64,
    minimum: u64,
) -> Result<Vec<Change>> {
    let target = c.market.id;
    for &(_, position, snap) in rows.iter().filter(|row| row.0 != target) {
        let prepared = position
            .prepare(snap.price, snap.index)
            .map_err(|_| Fault::Obligation)?;
        // A non-target leg is check-only. Every necessary checkpoint, loss recognition or collection
        // must already be committed by an explicit preparation instruction in this transaction.
        require!(
            prepared == position && prepared.trading >= 0 && prepared.funding >= 0,
            Fault::Obligation
        );
    }
    let &(_, before, snapshot) = rows
        .iter()
        .find(|r| r.0 == target)
        .ok_or(Fault::IncompletePortfolio)?;
    let (idx, mut sb) = withdrawal::settlement_shard(a, c.ledger.domain, target)?;
    let scale = rivalt_v03_core::SCALE;
    let pool = i128::try_from(sb.pool_subatoms / (scale as u128)).map_err(|_| Fault::Backing)?;
    let prepared = before
        .prepare(snapshot.price, snapshot.index)
        .map_err(|_| Fault::Arithmetic)?;
    let eligible = (prepared.trading + prepared.funding) / scale;
    let transfer = rivalt_v03_core::settlement::fund(
        before,
        snapshot.price,
        snapshot.index,
        cash.into(),
        pool,
        requested.into(),
        minimum.into(),
        false,
    )
    .map_err(|e| match e {
        rivalt_v03_core::Error::Minimum
            if eligible >= i128::from(minimum) && pool < i128::from(minimum) =>
        {
            Fault::InsufficientFundedPool
        }
        rivalt_v03_core::Error::Debt | rivalt_v03_core::Error::Minimum => Fault::Obligation,
        _ => Fault::Amount,
    })?;
    let paid = u64::try_from(transfer.paid).map_err(|_| Fault::Arithmetic)?;
    let mut sequence = None;
    if paid > 0 {
        let total = c.ledger.allocated()?;
        c.ledger.settlement_atoms = c
            .ledger
            .settlement_atoms
            .checked_sub(paid)
            .ok_or(Fault::Backing)?;
        c.ledger.active_atoms = c
            .ledger
            .active_atoms
            .checked_add(paid)
            .ok_or(Fault::Arithmetic)?;
        require!(total == c.ledger.allocated()?, Fault::Backing);
        sb.pool_subatoms = sb
            .pool_subatoms
            .checked_sub((transfer.paid * scale) as u128)
            .ok_or(Fault::Backing)?;
        advance(&mut sb.sequence)?;
        a.write(idx, &sb)?;
        sequence = Some(sb.sequence);
    }
    Ok(vec![Change {
        market: target,
        after: transfer.position,
        cash: u64::try_from(transfer.cash).map_err(|_| Fault::Arithmetic)?,
        resources: transfer.journal.resources,
        dust: 0,
        shard_sequence: sequence,
    }])
}

pub(crate) fn manage(ctx: &mut Context<ManageClaim>, action: Action) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let now = orders::now()?;
    let target = c.market.id;
    let snap = match action {
        Action::Collect => c.risk.current_snapshot(now, c.market_state.revision)?,
        Action::Pay { .. } => {
            require!(
                solana_instruction::syscalls::get_stack_height() == 1
                    && (*c.signer.address() == c.margin.owner
                        || (*c.signer.address() == c.margin.delegate
                            && c.margin.delegate_flags & 4 != 0
                            && now.time < c.margin.delegate_expiry)),
                Fault::Authority
            );
            #[cfg(feature = "local-recovery")]
            if matches!(c.risk.settlement_status, 1 | 2) && c.margin.mode == 0 && c.risk.has_isolated_default() {
                // Only the separately qualified branch may use a pending snapshot.
                // The ordinary gate remains unchanged for every other instruction.
                c.risk.current_snapshot(now, c.market_state.revision)?
            } else {
                c.risk.ordinary_snapshot(now, c.market_state.revision)?
            }
            #[cfg(not(feature = "local-recovery"))]
            c.risk.ordinary_snapshot(now, c.market_state.revision)?
        }
    };
    let mut rows = Vec::new();
    let mut isolated = None;
    let (cash, reserved) = if c.margin.mode == 0 {
        let (idx, ip) = load_isolated(&mut a, *c.margin.address(), target, &c.layout, &c.record)?;
        rows.push((target, ip.core.financial()?, snap));
        let balances = (ip.cash, ip.core.reservations);
        isolated = Some((idx, ip));
        balances
    } else {
        require!(
            c.record.financial == *c.margin.address()
                && c.record.indexed == 0
                && c.margin.slots.len() <= CAPACITY,
            Fault::IncompletePortfolio
        );
        for slot in &c.margin.slots {
            let s = if slot.market == target {
                snap
            } else {
                a.policy_snapshot(c.domain.id, *c.domain.address(), slot.market, now)?
                    .0
            };
            rows.push((slot.market, slot.financial()?, s));
        }
        require!(
            rows.iter().any(|r| r.0 == target),
            Fault::IncompletePortfolio
        );
        (c.margin.cash, c.margin.reserved)
    };
    let mut fraction = isolated.as_ref().map_or(0, |(_, ip)| ip.fraction());
    let prior_fraction = fraction;
    let units = rivalt_v03_core::risk::funded_units(cash.into(), fraction.into())
        .map_err(|_| Fault::Backing)?;
    let health = rivalt_v03_core::risk::portfolio_funded(units, reserved.into(), &rows)
        .map_err(|_| Fault::IncompletePortfolio)?;
    // A verified unresolved isolated deficit must enter the market-wide gate before an
    // ordinary settlement mutation can commit. The two instructions can share a transaction.
    require!(
        isolated.is_none() || health.equity >= 0 || c.risk.has_isolated_default(),
        Fault::DefaultEvidenceRequired
    );
    if cfg!(feature = "local-cross-sessions") && c.margin.mode == 1 {
        // A session collection retires only this case's proven obligations in the same commit.
        require!(c.margin.active_session() == 0, Fault::LiquidationSession);
        require!(health.equity >= 0, Fault::CrossDefaultRequired);
    }
    let changes = match action {
        Action::Collect => collect_rows(&mut a, c, cash, reserved, &rows, &mut fraction)?,
        Action::Pay { requested, minimum } => {
            #[cfg(feature = "local-recovery")]
            if c.risk.settlement_status != 0 {
                let (_, ip) = isolated.as_ref().ok_or(Fault::DefaultRestricted)?;
                let checked = paused::payment(&mut a, c, ip, snap, requested, minimum)?;
                let changes = pay(&mut a, c, cash, &rows, requested, minimum)?;
                let actual = &changes[0];
                require!(
                    actual.after == checked.transfer.position
                        && i128::from(actual.cash) == checked.transfer.cash
                        && actual.resources == checked.transfer.journal.resources
                        && c.ledger.active_atoms == checked.backing.active_atoms
                        && c.ledger.settlement_atoms == checked.backing.settlement_atoms,
                    Fault::Backing
                );
                changes
            } else {
                pay(&mut a, c, cash, &rows, requested, minimum)?
            }
            #[cfg(not(feature = "local-recovery"))]
            pay(&mut a, c, cash, &rows, requested, minimum)?
        }
    };
    let next_sequence = c.record.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
    let mut changed = false;
    let mut funded = false;
    for change in changes {
        let row_index = rows
            .binary_search_by_key(&change.market, |row| row.0)
            .map_err(|_| Fault::IncompletePortfolio)?;
        let (_, before, snapshot) = rows[row_index];
        if before == change.after && change.shard_sequence.is_none() {
            continue;
        }
        changed = true;
        funded |= change.shard_sequence.is_some();
        let slot = if let Some((idx, ip)) = &mut isolated {
            // Movement::plan records the next sequence. Plan from the untouched record.
            let movement = Movement::plan_funded(
                &mut a,
                &c.layout,
                &c.record,
                ip,
                change.after,
                change.cash,
                fraction,
            )?;
            let locations = apply_movements(&mut a, &c.layout, &[(0, movement)])?;
            c.record.set_location(locations[0]);
            #[cfg(feature = "local-recovery-shadow")]
            let previous = ip.core;
            ip.core.apply(change.after)?;
            ip.cash = change.cash;
            ip.set_fraction(fraction)?;
            #[cfg(feature = "local-recovery-shadow")]
            shadow::track(
                &mut a, &c.layout, c.record.financial,
                (&previous, prior_fraction), (&ip.core, ip.fraction()), false,
            )?;
            a.write(*idx, ip)?;
            ip.core
        } else {
            let slot = &mut c.margin.slots[row_index];
            #[cfg(feature = "local-recovery-shadow")]
            let previous = *slot;
            slot.apply(change.after)?;
            #[cfg(feature = "local-recovery-shadow")]
            shadow::cross(
                &mut a, *c.domain.address(), c.record.financial, Some(&c.layout), &previous, slot,
            )?;
            c.margin.cash = change.cash;
            c.margin.slots[row_index]
        };
        if prior_fraction != fraction {
            emit!(LaneFractionChanged {
                schema: VERSION,
                domain: *c.domain.address(),
                position: c.record.financial,
                market: target,
                generation: slot.generation,
                before_units: prior_fraction,
                after_units: fraction,
                sequence: next_sequence
            });
        }
        emit!(ClaimChanged {
            schema: VERSION,
            domain: *c.domain.address(),
            market: change.market,
            financial: c.record.financial,
            caller: *c.signer.address(),
            sequence: next_sequence,
            generation: slot.generation,
            q: slot.q,
            price: snapshot.price,
            funding_index: snapshot.index,
            basis: slot.basis,
            checkpoint: slot.checkpoint,
            trading: slot.trading,
            funding: slot.funding,
            cash: change.cash,
            resource_delta: change.resources,
            dust_credit: change.dust,
            shard_sequence: change.shard_sequence
        });
    }
    if changed {
        c.record.sequence = next_sequence;
        advance(&mut c.margin.sequence)?;
    }
    if funded {
        advance(&mut c.ledger.sequence)?;
    }
    a.finish()
}
