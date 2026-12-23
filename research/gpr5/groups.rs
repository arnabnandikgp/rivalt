// A sufficient class, independent of collateral and market movement. A
// separate census proves how many such rows remain after explicit review.
fn clean(p: Position) -> bool {
    matches!(p.q, -2 | -1)
        && p.trading == 0
        && p.funding == 0
        && p.checkpoint == 0
        && p.basis <= p.q * 100 * SCALE
        && p.basis % (2 * SCALE) == 0
}

fn grouped(a: &TakePositions) -> bool {
    a.layout.shards == 2
}

const FIRST: Location = Location {
    side: 1,
    page: 0,
    offset: 0,
};

// All omitted members must be in these cells. Every explicit witness was
// authenticated outside them. The global signed count proves completeness.
#[inline(never)]
fn summarize(
    a: &TakePositions,
    accounts: &mut Accounts,
    cut: &mut Cut,
    count: i64,
    clean_rows: i64,
    snap: Snapshot,
) -> Result<i128> {
    if !grouped(a) {
        require!(count == 0, Fault::Obligation);
        return Ok(0);
    }
    require!(
        count == clean_rows
            && count > 0
            && a.risk.default_epoch == 1
            && snap.index == 0
            && snap.price <= 88 * SCALE
            && snap.price > 0
            && snap.price % (2 * SCALE) == 0
            && a.position.core.q > 2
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
        let face = cell
            .q
            .checked_mul(snap.price)
            .and_then(|v| v.checked_sub(cell.w))
            .and_then(|v| v.checked_sub(cash))
            .ok_or(Fault::Arithmetic)?;
        require!(
            cell.generation == 1
                && cell.q < 0
                && face > 0
                && face % (2 * SCALE) == 0,
            Fault::Obligation
        );
        cut.groups.push((shard, id, cell, face));
        cut.face = cut.face.checked_add(face).ok_or(Fault::Arithmetic)?;
        members += i64::from(cell.members);
        q = q.checked_add(cell.q).ok_or(Fault::Arithmetic)?;
    }
    require!(members == count, Fault::Obligation);
    Ok(q)
}

// Amounts moved from the receipt into one exclusive source entitlement
// remain in settlement custody until an authorized payout. Never free cash.
fn assign(receipt: &mut DefaultCase, face: i128) -> Result<i128> {
    let award = exact(receipt.face, receipt.budget, face).ok_or(Fault::Obligation)?;
    require!(
        award > 0
            && award % SCALE == 0
            && award <= receipt.remaining
            && face <= receipt.outstanding,
        Fault::Obligation
    );
    receipt.remaining -= award;
    receipt.outstanding -= face;
    require!(
        (receipt.outstanding == 0) == (receipt.remaining == 0),
        Fault::Backing
    );
    Ok(award)
}

// Apply the same affine rebase to every row. For a qualifying short the
// post-key is in [P, K] and the minimum recovered gain per lot exceeds MM.
#[inline(never)]
fn apply_groups(
    accounts: &mut Accounts,
    a: &TakePositions,
    cut: &Cut,
    receipt: &DefaultCase,
) -> Result<()> {
    if !cut.groups.is_empty() {
        require!(
            receipt.budget.checked_mul(2) == Some(receipt.face),
            Fault::Obligation
        );
        for &(shard, id, old, face) in &cut.groups {
            ticks::apply_recovery(
                &mut accounts.views[id],
                &a.layout,
                shard,
                FIRST,
                old,
                face / 2,
            )?;
        }
    }
    Ok(())
}

#[inline(never)]
pub(super) fn project(accounts: &mut Accounts, c: &mut ManageClaim) -> Result<()> {
    let (ev, mut receipt) = case(accounts, c.ledger.domain, c.market.id, 1)?;
    let r = &mut c.record;
    let idx = accounts.lookup(r.financial, true, Fault::Backing)?;
    let mut ip: Isolated = accounts.read(idx)?;
    require!(
        receipt.budget > 0
            && receipt.budget.checked_mul(2) == Some(receipt.face)
            && c.layout.shards == 2
            && r.cohort_generation == 1
            && ip.closed == 0
            && ip.version == VERSION
            && ip.core.market == c.market.id
            && ip.margin == *c.margin.address()
            && !ip.historical
            && !ip.core.has_orders()
            && ip.core.reservations == 0
            && r.financial
                == key(&[
                    b"iso",
                    ip.margin.as_ref(),
                    &c.market.id.to_le_bytes(),
                    &ip.sub_id.to_le_bytes()
                ]),
        Fault::StaleMembership
    );
    let mut p = ip.core.financial()?;
    require!(
        clean(p)
            && r.checked_old(contribution(p, ip.cash, ip.fraction())?, &c.layout)? == Some(FIRST),
        Fault::StaleMembership
    );
    let gross = p.open(receipt.seal_price).map_err(|_| Fault::Arithmetic)?;
    let award = assign(&mut receipt, gross)?;
    p.basis = p.q.checked_mul(receipt.seal_price).ok_or(Fault::Arithmetic)?;
    p.trading = award;
    ip.historical = true;
    ip.reserved_face = award;
    ip.locked_units = award;
    ip.credit_epoch = 1;
    ip.core.apply_proven(p)?;
    advance(&mut r.cohort_generation)?;
    advance(&mut r.sequence)?;
    old_membership(accounts, &c.layout, r, &ip)?;
    accounts.finish()?;
    accounts.write(ev, &receipt)?;
    accounts.write(idx, &ip)
}
