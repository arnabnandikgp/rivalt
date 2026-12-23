// Only the writer that just applied a movement can add one to the bound.
// One canonical isolated slot per capital owner in this experimental class.
// Large short, receiver and cross wallet are never counted here.
#[inline(never)]
pub(super) fn certify_fill(
    a: &mut Accounts,
    c: &ExecuteMarket,
    ip: &Isolated,
    location: Option<(Location, u64)>,
) -> Result<()> {
    let Some((loc, generation)) = location else {
        return Ok(());
    };
    let m = &c.margin;
    if m.kind != 0
        || m.id != 33
        || m.reserved != 0
        || m.home_shard != 0
        || m.mode != 0
        || ip.margin != *m.address()
        || ip.sub_id != 0
        || ip.core.has_orders()
        || ip.core.reservations != 0
        || ip.fraction() != 0
        || ip.historical
        || ip.credit_epoch != 0
        || ip.locked_units != 0
        || ip.reserved_face != 0
    {
        return Ok(());
    }
    let p = ip.core.financial()?;
    let (expected, cash, basis) = match (c.risk.default_epoch, generation, p.q) {
        (0, 1, 1) => (OLD_LONG, 55, 120),
        (0, 1, -1) => (OLD_SHORT, 23, -120),
        (1, 2, 2) => (OLD_LONG, 22, 176),
        _ => return Ok(()),
    };
    if loc != expected
        || ip.cash != cash
        || p.basis != basis * SCALE
        || p.trading != 0
        || p.funding != 0
        || p.checkpoint != 0
    {
        return Ok(());
    }
    // Reuse authentication of the final record, cash and contribution.
    early(ip, &c.record, &c.layout)?;
    let j = a.page(c.layout.market, c.record.shard, loc)?;
    ticks::certify(&mut a.views[j], &c.layout, c.record.shard, loc, generation)
}

#[inline(never)]
fn cover(a: &mut Accounts, c: &OffsetWave) -> Result<()> {
    let n = c.evidence.group_members;
    for (loc, expected, extra) in [(OLD_LONG, n, 0), (OLD_SHORT, n / 3, 1)] {
        let mut count = 0u32;
        let mut members = 0u32;
        for sh in 0..2 {
            let j = a.page(c.layout.market, sh, loc)?;
            let view = &a.views[j];
            let (_, cell) = ticks::read_cell(view, &c.layout, sh, loc)?;
            let lower = ticks::certified(view, loc)?;
            require!(
                cell.generation == 2 && cell.members > 0 && lower <= cell.members,
                Fault::StaleMembership
            );
            count = count.checked_add(lower).ok_or(Fault::Arithmetic)?;
            members = members.checked_add(cell.members).ok_or(Fault::Arithmetic)?;
        }
        // The one uncounted short must be proved separately by pivot before commit.
        require!(
            count == expected && members == expected + extra,
            Fault::IncompletePortfolio
        );
    }
    Ok(())
}
