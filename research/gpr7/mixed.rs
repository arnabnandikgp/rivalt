// Signed laboratory class. All predicates here depend only on position
// fields updated in the inherited stripe census. Cash checks live in cells.
fn clean(p: Position) -> bool {
    matches!(p.q, -1 | 1)
        && p.basis == p.q * 120 * SCALE
        && p.checkpoint == 0
        && p.trading == 0
        && p.funding == 0
}

const DEBIT: Location = Location {
    side: 0,
    page: 0,
    offset: 3,
};
const GAIN: Location = Location {
    side: 1,
    page: 0,
    offset: 6,
};

fn covered(side: u8, page: i64, offset: u8) -> bool {
    page == 0 && matches!((side, offset), (0, 3) | (1, 6))
}

fn grouped(a: &TakePositions) -> bool {
    a.layout.shards == 2 && a.layout.tick_width == 20_500_000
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
            && a.risk.default_epoch == 1
            && a.position.core.q > 2
            && snap.maintenance_bps <= 500
            && snap.price == 88 * SCALE
            && snap.index == 0
            && count == clean_rows
            && count > 0,
        Fault::Obligation
    );
    let mut members = 0i64;
    let mut net = 0i128;
    for loc in [DEBIT, GAIN] {
        for shard in 0..2 {
            let id = accounts.page(a.market.id, shard, loc)?;
            let view = &accounts.views[id];
            let (_, cell) = ticks::read_cell(view, &a.layout, shard, loc)?;
            if cell.members == 0 {
                continue;
            }
            let n = i128::from(cell.members);
            let amount = n * 32 * SCALE;
            require!(
                cell.generation == 1
                    && cell.cash == u128::from(ticks::recovery_atoms(view, loc)?) * SCALE as u128,
                Fault::Backing
            );
            if loc == DEBIT {
                // K < 82. Paying 32 leaves more than 6 per lot at P=88.
                require!(cell.q == n && cell.cash > amount as u128, Fault::Obligation);
                cut.collected = cut
                    .collected
                    .checked_add(u64::from(cell.members) * 32)
                    .ok_or(Fault::Arithmetic)?;
            } else {
                // No fractional cash anywhere in this cell. Integral K<143.5
                // and mean K=143 force every member to have K=143.
                require!(
                    cell.q == -n && cell.w == -143 * n * SCALE,
                    Fault::Obligation
                );
                cut.face = cut.face.checked_add(amount).ok_or(Fault::Arithmetic)?;
            }
            cut.groups.push((shard, id, cell, amount));
            net += cell.q;
            members += i64::from(cell.members);
        }
    }
    require!(members == count, Fault::Obligation);
    Ok(net)
}

#[inline(never)]
fn apply_groups(
    accounts: &mut Accounts,
    a: &TakePositions,
    cut: &Cut,
    receipt: &DefaultCase,
) -> Result<()> {
    require!(
        receipt.face.checked_mul(3)
            == Some(receipt.budget.checked_mul(4).ok_or(Fault::Arithmetic)?),
        Fault::Obligation
    );
    for &(shard, id, old, amount) in &cut.groups {
        let (loc, adjust) = if old.q > 0 {
            (DEBIT, amount)
        } else {
            (GAIN, amount / 4)
        };
        ticks::apply_recovery(&mut accounts.views[id], &a.layout, shard, loc, old, adjust)?;
    }
    Ok(())
}

// Reuse the release collector over the entire portfolio. No other settlement
// shard is supplied, so require no financial change outside the target leg.
// A later failure anywhere in the instruction rolls the projected row back.
#[inline(never)]
fn one_wallet(
    a: &TakePositions,
    accounts: &mut Accounts,
    record: usize,
    mut r: ExecutionRecord,
    snap: Snapshot,
    cut: &mut Cut,
) -> Result<i128> {
    require!(
        r.cross == 1
            && r.indexed == 0
            && r.domain == *a.domain.address()
            && r.version == VERSION
            && *accounts.views[record].address() == key(&[b"exec", r.financial.as_ref()]),
        Fault::Backing
    );
    let idx = accounts.lookup(r.financial, true, Fault::IncompletePortfolio)?;
    let mut m: Margin = accounts.read(idx)?;
    require!(
        m.domain == r.domain
            && m.version == VERSION
            && m.mode == 1
            && m.kind == 0
            && m.closed == 0
            && m.home_shard == 0
            && m.reserved == 0
            && m.active_session() == 0
            && (2..=CAPACITY).contains(&m.slots.len())
            && r.financial == key(&[b"margin", m.owner.as_ref(), &m.id.to_le_bytes()]),
        Fault::Obligation
    );
    let now = orders::now()?;
    let mut rows = Vec::with_capacity(m.slots.len());
    for s in &m.slots {
        require!(!s.has_orders() && s.reservations == 0, Fault::Obligation);
        let mark = if s.market == a.market.id {
            snap
        } else {
            accounts.snapshot(a.domain.id, r.domain, s.market, now)?
        };
        rows.push((s.market, s.financial()?, mark));
    }
    let target = rows
        .iter()
        .position(|x| x.0 == a.market.id)
        .ok_or(Fault::IncompletePortfolio)?;
    let before = rows[target].1;
    require!(before.q > 0, Fault::Obligation);
    let (cash, plan) = rivalt_v03_core::settlement::collect_portfolio(m.cash.into(), 0, &rows)
        .map_err(|_| Fault::IncompletePortfolio)?;
    for (i, step) in plan.iter().enumerate() {
        if i != target {
            require!(
                step.position == rows[i].1 && step.pool_subatoms == 0,
                Fault::Obligation
            );
        }
    }
    let row = &plan[target];
    let debit = i128::from(m.cash) - cash;
    require!(
        debit > 0
            && debit * SCALE == row.pool_subatoms
            && row.dust_subatoms == 0
            && row.position.q == before.q
            && row.position.basis == snap.price * before.q
            && row.position.trading == 0
            && row.position.funding == 0
            && row.position.checkpoint == 0,
        Fault::Obligation
    );
    rows[target].1 = row.position;
    let health =
        rivalt_v03_core::risk::portfolio(cash, 0, &rows).map_err(|_| Fault::IncompletePortfolio)?;
    require!(health.surplus_bps > 0, Fault::Obligation);
    cut.collected = cut
        .collected
        .checked_add(u64::try_from(debit).map_err(|_| Fault::Arithmetic)?)
        .ok_or(Fault::Arithmetic)?;
    m.slots[target].apply_proven(row.position)?;
    m.cash = u64::try_from(cash).map_err(|_| Fault::Arithmetic)?;
    advance(&mut m.sequence)?;
    advance(&mut r.sequence)?;
    accounts.write(idx, &m)?;
    accounts.write(record, &r)?;
    Ok(before.q)
}

#[inline(never)]
pub(super) fn project(accounts: &mut Accounts, c: &mut ManageClaim) -> Result<()> {
    let (idx_receipt, mut receipt) = case(accounts, c.ledger.domain, c.market.id, 1)?;
    // AUTHENTICATE_HOLDER
    let old = contribution(p, ip.cash, ip.fraction())?;
    p.basis = p.q * receipt.seal_price;
    if p.q > 0 {
        ip.cash = ip.cash.checked_sub(32).ok_or(Fault::Backing)?;
    } else {
        let award = assign(&mut receipt, 32 * SCALE)?;
        p.trading = award;
        ip.historical = true;
        ip.reserved_face = award;
        ip.locked_units = award;
        ip.credit_epoch = 1;
        accounts.write(idx_receipt, &receipt)?;
    }
    let updated = contribution(p, ip.cash, ip.fraction())?;
    require!(
        old.q == updated.q && updated.w == old.w + if p.q < 0 { 8 * SCALE } else { 0 },
        Fault::Backing
    );
    ip.core.apply_proven(p)?;
    advance(&mut r.cohort_generation)?;
    advance(&mut r.sequence)?;
    old_membership(accounts, &c.layout, r, &ip)?;
    accounts.finish()?;
    accounts.write(idx, &ip)
}
