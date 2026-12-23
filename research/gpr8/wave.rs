// Included into the generated GPR7 recovery module. A group witness never
// changes the position-specific authority or deficit of the recorded case.
#[inline(never)]
pub(super) fn observe_wave(
    a: &mut Accounts,
    c: &mut RecordDefault,
    mark: i128,
    index: i128,
) -> Result<()> {
    require!(
        c.layout.tick_width == 20_500_000
            && c.layout.shards == 2
            && c.record.indexed == 1
            && (c.record.side != 0 || c.record.page_id != 0 || c.record.offset != 3),
        Fault::RiskLayout
    );
    let x = mark.checked_sub(index).ok_or(Fault::Arithmetic)?;
    // For a long, E=q*(P-F-K). The *equity* threshold must clear
    // the lower edge, not merely the maintenance threshold.
    require!(x < 615 * SCALE / 10, Fault::NoVerifiedDeficit);
    let e = &mut c.evidence;
    for shard in 0..2 {
        let i = a.witness(
            DEBIT.address(c.market.id, shard).0,
            Fault::MissingPreparedPage,
        )?;
        let (cell, _) = ticks::frozen_cell(&a.views[i], &c.layout, shard, DEBIT, 2)?;
        let gap = cell
            .w
            .checked_sub(cell.q.checked_mul(x).ok_or(Fault::Arithmetic)?)
            .ok_or(Fault::Arithmetic)?;
        require!(cell.q > 0 && gap > 0, Fault::NoVerifiedDeficit);
        e.group_members = e
            .group_members
            .checked_add(cell.members)
            .ok_or(Fault::Arithmetic)?;
        e.group_lots = e.group_lots.checked_add(cell.q).ok_or(Fault::Arithmetic)?;
        e.group_gap = e.group_gap.checked_add(gap).ok_or(Fault::Arithmetic)?;
    }
    Ok(())
}

#[inline(never)]
pub(super) fn debit_seal(a: &mut Accounts, domain: Address, market: u32) -> Result<()> {
    let addr = key(&[
        b"default_case",
        domain.as_ref(),
        &market.to_le_bytes(),
        &1u64.to_le_bytes(),
    ]);
    let i = a.witness(addr, Fault::DefaultEpoch)?;
    let c: DefaultCase = a.read(i)?;
    require!(
        c.version == VERSION
            && c.domain == domain
            && c.market == market
            && c.epoch == 1
            && c.budget > 0
            && c.face.checked_mul(3) == Some(c.budget.checked_mul(4).ok_or(Fault::Arithmetic)?)
            && c.seal_price == 88 * SCALE
            && c.seal_index == 0,
        Fault::DefaultEpoch
    );
    Ok(())
}

// Catch up the already-collected G1 debit on the individual account.
// G1 has already moved the funds. The original G2 membership test and
// frozen receipt now consume the projected position in the same transaction.
#[inline(never)]
pub(super) fn debit_before_receipt(
    a: &mut Accounts,
    domain: Address,
    market: u32,
    ip: &mut Isolated,
    rec: &mut ExecutionRecord,
) -> Result<()> {
    debit_seal(a, domain, market)?;
    let mut p = ip.core.financial()?;
    let old = contribution(p, ip.cash, ip.fraction())?;
    require!(
        rec.cohort_generation == 1
            && rec.side == 0
            && rec.page_id == 0
            && rec.offset == 3
            && ip.closed == 0
            && ip.version == VERSION
            && ip.core.market == market
            && !ip.historical
            && !ip.core.has_orders()
            && ip.core.reservations == 0
            && ip.fraction() == 0
            && clean(p)
            && p.q == 1
            && old.w >= 615 * SCALE / 10
            && old.w < 82 * SCALE,
        Fault::StaleMembership
    );
    ip.cash = ip.cash.checked_sub(32).ok_or(Fault::Backing)?;
    p.basis = 88 * SCALE;
    require!(contribution(p, ip.cash, 0)?.w == old.w, Fault::Backing);
    ip.core.apply_proven(p)?;
    advance(&mut rec.cohort_generation)?;
    advance(&mut rec.sequence)
}
