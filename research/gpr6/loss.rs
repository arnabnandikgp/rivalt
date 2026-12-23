// Sufficient immutable predicates for a covered debit. Membership proves
// the remaining bounds on cash. The GPR5 census updates on matched fills.
fn clean(p: Position) -> bool {
    matches!(p.q, 1 | 2)
        && p.trading == 0
        && p.funding == 0
        && p.checkpoint == 0
        && p.basis >= p.q * 100 * SCALE
        && p.basis % SCALE == 0
}

fn grouped(a: &TakePositions) -> bool {
    a.layout.shards == 2
}

// K in [61.5,82). At any allowed P, P-K > .05P.
// Entry >= 100. Hence losses are positive, integral and fully funded.
const FIRST: Location = Location {
    side: 0,
    page: 0,
    offset: 3,
};

fn valid_snapshot(p: i128, index: i128) -> bool {
    index == 0 && p % SCALE == 0 && (88 * SCALE..100 * SCALE).contains(&p)
}

#[inline(never)]
fn summarize(
    a: &TakePositions,
    accounts: &mut Accounts,
    cut: &mut Cut,
    count: i64,
    clean_rows: i64,
    snap: Snapshot,
) -> Result<i128> {
    require!(
        grouped(a)
            && a.layout.tick_width == 20_500_000
            && count == clean_rows
            && count > 0
            && a.risk.default_epoch == 1
            && a.position.core.q > 2
            && valid_snapshot(snap.price, snap.index)
            && snap.maintenance_bps <= 500,
        Fault::Obligation
    );
    let mut q = 0i128;
    let mut members = 0i64;
    for shard in 0..a.layout.shards {
        let id = accounts.page(a.market.id, shard, FIRST)?;
        let (_, cell) = ticks::read_cell(&accounts.views[id], &a.layout, shard, FIRST)?;
        if cell.members == 0 {
            continue;
        }
        let cash = i128::try_from(cell.cash).map_err(|_| Fault::Arithmetic)?;
        let after = cell
            .q
            .checked_mul(snap.price)
            .and_then(|v| v.checked_sub(cell.w))
            .ok_or(Fault::Arithmetic)?;
        let debit = cash.checked_sub(after).ok_or(Fault::Arithmetic)?;
        let n = i128::from(cell.members);
        require!(
            cell.generation == 1
                && (n..=2 * n).contains(&cell.q)
                && after > 0
                && debit > 0
                && debit % SCALE == 0,
            Fault::Obligation
        );
        let atoms = u64::try_from(debit / SCALE).map_err(|_| Fault::Arithmetic)?;
        cut.collected = cut.collected.checked_add(atoms).ok_or(Fault::Arithmetic)?;
        cut.groups.push((shard, id, cell, debit));
        members += i64::from(cell.members);
        q = q.checked_add(cell.q).ok_or(Fault::Arithmetic)?;
    }
    require!(members == count, Fault::Obligation);
    Ok(q)
}

#[inline(never)]
fn apply_groups(accounts: &mut Accounts, a: &TakePositions, cut: &Cut) -> Result<()> {
    for &(shard, id, old, debit) in &cut.groups {
        ticks::apply_recovery(&mut accounts.views[id], &a.layout, shard, FIRST, old, debit)?;
    }
    Ok(())
}

// Normalize an old row against the immutable terms. This step must neither
// move backing nor need the current price to equal the historical mark.
#[inline(never)]
pub(super) fn project(accounts: &mut Accounts, c: &mut ManageClaim) -> Result<()> {
    let domain = c.ledger.domain;
    let market = c.market.id;
    let address = key(&[
        b"default_case",
        domain.as_ref(),
        &market.to_le_bytes(),
        &1u64.to_le_bytes(),
    ]);
    let slot = accounts.witness(address, Fault::DefaultEpoch)?;
    let receipt: DefaultCase = accounts.read(slot)?;
    require!(
        receipt.version == VERSION
            && receipt.domain == domain
            && receipt.market == market
            && receipt.epoch == 1
            && c.layout.tick_width == 20_500_000,
        Fault::DefaultEpoch
    );
    // AUTHENTICATE_HOLDER
    let old = contribution(p, ip.cash, ip.fraction())?;
    let basis =
        p.q.checked_mul(receipt.seal_price)
            .ok_or(Fault::Arithmetic)?;
    let debit = p.basis.checked_sub(basis).ok_or(Fault::Arithmetic)?;
    require!(debit > 0 && debit % SCALE == 0, Fault::Obligation);
    ip.cash = ip
        .cash
        .checked_sub(u64::try_from(debit / SCALE).map_err(|_| Fault::Arithmetic)?)
        .ok_or(Fault::Backing)?;
    p.basis = basis;
    let after = contribution(p, ip.cash, ip.fraction())?;
    require!(old.w == after.w && old.q == after.q, Fault::Backing);
    ip.core.apply_proven(p)?;
    advance(&mut r.cohort_generation)?;
    advance(&mut r.sequence)?;
    old_membership(accounts, &c.layout, r, &ip)?;
    accounts.finish()?;
    accounts.write(idx, &ip)
}
