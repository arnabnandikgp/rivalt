use super::*;
use rivalt_v03_core::withdrawal::{plan, Collection};

pub(super) fn settlement_shard(
    a: &mut Accounts,
    domain: Address,
    market: u32,
) -> Result<(usize, SettlementShard)> {
    let id = market.to_le_bytes();
    let idx = a.lookup(
        key(&[b"settle", &id, &0u16.to_le_bytes()]),
        true,
        Fault::IncompletePortfolio,
    )?;
    let sb: SettlementShard = a.read(idx)?;
    require!(
        sb.version == VERSION && sb.market == market && sb.shard == 0 && sb.domain == domain,
        Fault::Version
    );
    Ok((idx, sb))
}

pub(super) fn credit_collection(
    a: &mut Accounts,
    ledger: &mut CashLedger,
    row: &Collection,
) -> Result<SettlementShard> {
    let (idx, mut sb) = settlement_shard(a, ledger.domain, row.market)?;
    let total = ledger.allocated()?;
    let atoms = u64::try_from(row.atoms).map_err(|_| Fault::Amount)?;
    ledger.active_atoms = ledger
        .active_atoms
        .checked_sub(atoms)
        .ok_or(Fault::Backing)?;
    ledger.settlement_atoms = ledger
        .settlement_atoms
        .checked_add(atoms)
        .ok_or(Fault::Arithmetic)?;
    require!(ledger.allocated()? == total, Fault::Backing);
    sb.pool_subatoms = sb
        .pool_subatoms
        .checked_add(row.pool_subatoms as u128)
        .ok_or(Fault::Arithmetic)?;
    sb.dust_subatoms = sb
        .dust_subatoms
        .checked_add(row.dust_subatoms as u128)
        .ok_or(Fault::Arithmetic)?;
    advance(&mut sb.sequence)?;
    a.write(idx, &sb)?;
    Ok(sb)
}

fn collect(
    a: &mut Accounts,
    ledger: &mut CashLedger,
    owner_account: Address,
    row: &Collection,
    previous: &Slot,
) -> Result<()> {
    if row.pool_subatoms == 0 {
        return Ok(());
    }
    let sb = credit_collection(a, ledger, row)?;
    let atoms = u64::try_from(row.atoms).map_err(|_| Fault::Arithmetic)?;
    emit!(WithdrawalCollection {
        schema: VERSION,
        domain: sb.domain,
        market: row.market,
        account: owner_account,
        sequence: sb.sequence,
        atoms,
        lots: previous.q,
        basis: previous.basis,
        trading_before: previous.trading,
        funding_before: previous.funding,
        checkpoint_before: previous.checkpoint,
        checkpoint_after: row.position.checkpoint,
        pool_credit: row.pool_subatoms as u128,
        dust_credit: row.dust_subatoms as u128,
        pool_after: sb.pool_subatoms,
        dust_after: sb.dust_subatoms,
    });
    Ok(())
}

pub(crate) fn cross(ctx: &mut Context<Cash>, amount: u64) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    require!(
        c.margin.mode == 1 && c.margin.kind == 0 && c.margin.slots.len() <= CAPACITY,
        Fault::Mode
    );
    let now = orders::now()?;
    let mut rows = Vec::with_capacity(c.margin.slots.len());
    for slot in &c.margin.slots {
        let snapshot = a
            .policy_snapshot(c.domain.id, *c.domain.address(), slot.market, now)?
            .0;
        rows.push((slot.market, slot.financial()?, snapshot));
    }
    let p = plan(
        c.margin.cash.into(),
        c.margin.reserved.into(),
        amount.into(),
        &rows,
    )
    .map_err(|_| Fault::Obligation)?;
    let owner_account = *c.margin.address();
    for (slot, row) in c.margin.slots.iter_mut().zip(&p.collections) {
        collect(&mut a, &mut c.ledger, owner_account, row, slot)?;
        #[cfg(feature = "local-recovery-shadow")]
        let previous = *slot;
        slot.apply(row.position)?;
        #[cfg(feature = "local-recovery-shadow")]
        shadow::cross(&mut a, *c.domain.address(), owner_account, None, &previous, slot)?;
    }
    a.finish()?;
    c.margin.cash = u64::try_from(p.available_cash).map_err(|_| Fault::Arithmetic)?;
    Ok(())
}

pub(crate) fn isolated(ctx: &mut Context<ReleasePositionCash>, amount: u64) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let ip = &mut c.position;
    let (snapshot, _restricted) = a.policy_snapshot(
        c.domain.id,
        *c.domain.address(),
        ip.core.market,
        orders::now()?,
    )?;
    old_membership(&mut a, &c.layout, &c.record, ip)?;
    let rows = [(ip.core.market, ip.core.financial()?, snapshot)];
    let p = plan(
        ip.cash.into(),
        ip.core.reservations.into(),
        amount.into(),
        &rows,
    )
    .map_err(|_| Fault::Obligation)?;
    let row = &p.collections[0];
    let (after, free) = rivalt_v03_core::settlement::move_funded(
        u64::try_from(p.available_cash).map_err(|_| Fault::Arithmetic)?,
        c.margin.cash,
        amount,
    )
    .map_err(|_| Fault::Amount)?;
    let movement = Movement::plan(&mut a, &c.layout, &c.record, ip, row.position, after)?;
    collect(&mut a, &mut c.ledger, *ip.address(), row, &ip.core)?;
    #[cfg(not(feature = "local-recovery-shadow"))]
    a.finish()?;
    #[cfg(feature = "local-recovery-shadow")]
    let previous = ip.core;
    let locations = apply_movements(&mut a, &c.layout, &[(0, movement)])?;
    c.record.set_location(locations[0]);
    ip.core.apply(row.position)?;
    #[cfg(feature = "local-recovery-shadow")]
    shadow::track(
        &mut a, &c.layout, *ip.address(),
        (&previous, ip.fraction()), (&ip.core, ip.fraction()), false,
    )?;
    #[cfg(feature = "local-recovery-shadow")]
    a.finish()?;
    ip.cash = after;
    c.margin.cash = free;
    advance(&mut c.record.sequence)?;
    advance(&mut c.margin.sequence)?;
    if row.atoms != 0 {
        advance(&mut c.ledger.sequence)?;
    }
    record_movement(
        2,
        *c.domain.address(),
        *c.owner.address(),
        *ip.address(),
        *c.margin.address(),
        amount,
        after,
        free,
        c.margin.sequence,
    )
}

/// Owner-only internal transfer. Only an actual debt collection touches settlement accounts.
pub(crate) fn maker(
    ctx: &mut Context<AdjustMakerCapital>,
    amount: u64,
    to_lane: bool,
    expected_margin_sequence: u64,
    expected_record_sequence: u64,
) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let ip = &mut c.position;
    require!(
        c.margin.sequence == expected_margin_sequence
            && c.record.sequence == expected_record_sequence,
        Fault::StaleMembership
    );
    old_membership(&mut accounts, &c.layout, &c.record, ip)?;
    let prior_fraction = ip.fraction();
    let mut fraction = prior_fraction;
    let prior = ip.core.financial()?;
    let mut post = prior;
    let mut cash = ip.cash;
    let mut free = c.margin.cash;
    if to_lane {
        move_atoms(&mut free, &mut cash, amount)?;
        rivalt_v03_core::risk::funded_units(cash.into(), fraction.into())
            .map_err(|_| Fault::Amount)?;
    } else {
        let (snapshot, _) = accounts.policy_snapshot(
            c.domain.id,
            *c.domain.address(),
            c.lane.market,
            orders::now()?,
        )?;
        use rivalt_v03_core::withdrawal::{plan_maker_release, MakerLimits};
        let plan = plan_maker_release(
            c.lane.market,
            post,
            snapshot,
            cash,
            fraction,
            amount,
            MakerLimits {
                reserved_cash: ip.core.reservations,
                stress_bps: c.budget.maker_stress_bps,
                base_limit: c.lane.base_limit,
                reserved_base: c.lane.reserved_base,
            },
        )
        .map_err(|_| Fault::Obligation)?;
        free = free
            .checked_add(amount)
            .filter(|x| *x <= MAX_ATOMS)
            .ok_or(Fault::Amount)?;
        let row = plan.collection;
        post = row.position;
        cash = plan.cash;
        fraction = plan.fraction;
        let mut shard_sequence = None;
        if row.pool_subatoms > 0 {
            let ledger_idx = accounts.lookup(
                key(&[b"cash", &c.domain.id.to_le_bytes(), &0u16.to_le_bytes()]),
                true,
                Fault::Backing,
            )?;
            let mut ledger: CashLedger = accounts.read(ledger_idx)?;
            require!(
                ledger.version == CASH_VERSION
                    && ledger.domain == *c.domain.address()
                    && ledger.shard == 0,
                Fault::Backing
            );
            shard_sequence = Some(credit_collection(&mut accounts, &mut ledger, &row)?.sequence);
            advance(&mut ledger.sequence)?;
            accounts.write(ledger_idx, &ledger)?;
        }
        if prior != post || shard_sequence.is_some() {
            emit!(settlement::ClaimChanged {
                schema: VERSION,
                domain: *c.domain.address(),
                market: c.lane.market,
                financial: *ip.address(),
                caller: c.margin.owner,
                sequence: c.record.sequence.checked_add(1).ok_or(Fault::Arithmetic)?,
                generation: ip.core.generation,
                q: ip.core.q,
                price: snapshot.price,
                funding_index: snapshot.index,
                basis: post.basis,
                checkpoint: post.checkpoint,
                trading: post.trading,
                funding: post.funding,
                cash,
                resource_delta: row.pool_subatoms,
                dust_credit: u128::try_from(row.dust_subatoms).map_err(|_| Fault::Arithmetic)?,
                shard_sequence,
            });
        }
    }
    let movement = Movement::plan_funded(
        &mut accounts,
        &c.layout,
        &c.record,
        ip,
        post,
        cash,
        fraction,
    )?;
    #[cfg(not(feature = "local-recovery-shadow"))]
    accounts.finish()?;
    #[cfg(feature = "local-recovery-shadow")]
    let previous = ip.core;
    let locations = apply_movements(&mut accounts, &c.layout, &[(0, movement)])?;
    c.record.set_location(locations[0]);
    ip.core.apply(post)?;
    ip.cash = cash;
    ip.set_fraction(fraction)?;
    #[cfg(feature = "local-recovery-shadow")]
    shadow::track(
        &mut accounts, &c.layout, *ip.address(),
        (&previous, prior_fraction), (&ip.core, fraction), false,
    )?;
    #[cfg(feature = "local-recovery-shadow")]
    accounts.finish()?;
    c.margin.cash = free;
    advance(&mut c.record.sequence)?;
    advance(&mut c.lane.sequence)?;
    advance(&mut c.margin.sequence)?;
    if fraction != prior_fraction {
        emit!(settlement::LaneFractionChanged {
            schema: VERSION,
            domain: *c.domain.address(),
            market: c.lane.market,
            position: *ip.address(),
            generation: ip.core.generation,
            before_units: prior_fraction,
            after_units: fraction,
            sequence: c.record.sequence,
        });
    }
    let root = *c.margin.address();
    let lane = *ip.address();
    let (from, to, source_cash, dest_cash) = if to_lane {
        (root, lane, free, cash)
    } else {
        (lane, root, cash, free)
    };
    record_movement(
        2,
        *c.domain.address(),
        c.margin.owner,
        from,
        to,
        amount,
        source_cash,
        dest_cash,
        c.margin.sequence,
    )?;
    record_budget(*c.domain.address(), &c.lane, &c.budget, cash)
}
