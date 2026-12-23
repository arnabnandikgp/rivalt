// cells excludes the page header. Preserve the GPR10 sequence at the very end.
fn bound_at(loc: Location) -> usize {
    TICKS * (CELL_BYTES + 8) + 4 * usize::from(loc.offset)
}
fn bound(cells: &[u8], loc: Location) -> Result<u32> {
    let at = bound_at(loc);
    Ok(u32::from_le_bytes(
        cells[at..at + 4]
            .try_into()
            .map_err(|_| Fault::RiskLayout)?,
    ))
}
fn store_bound(cells: &mut [u8], loc: Location, count: u32) {
    let at = bound_at(loc);
    cells[at..at + 4].copy_from_slice(&count.to_le_bytes());
}
pub(crate) fn certified(view: &AccountView, loc: Location) -> Result<u32> {
    bound(&view.try_borrow()?[8 + RiskTickPage::INIT_SPACE..], loc)
}
pub(crate) fn certify(
    view: &mut AccountView,
    layout: &RiskLayout,
    shard: u16,
    loc: Location,
    generation: u64,
) -> Result<()> {
    let (_, cell) = read_cell(view, layout, shard, loc)?;
    require!(
        cell.generation == generation && view.is_writable(),
        Fault::StaleMembership
    );
    let cells = &mut view.try_borrow_mut()?[8 + RiskTickPage::INIT_SPACE..];
    let n = include_verified(bound(cells, loc)?, cell.members).ok_or(Fault::Backing)?;
    store_bound(cells, loc, n);
    Ok(())
}
