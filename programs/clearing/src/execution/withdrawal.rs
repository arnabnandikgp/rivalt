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
        slot.apply(row.position)?;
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
    a.finish()?;
    let locations = apply_movements(&mut a, &c.layout, &[(0, movement)])?;
    c.record.set_location(locations[0]);
    ip.core.apply(row.position)?;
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
