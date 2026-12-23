// Optional new-page layout. One conservative high-water byte per long cell.
// Only the bounded long page in the test market supports this witness.
// Long G1 loss collection leaves W/q unchanged. Retirement empties a cell,
// so its first subsequent addition initializes a fresh envelope.
#[inline(never)]
fn record_edge(
    cells: &mut [u8],
    layout: &RiskLayout,
    loc: Location,
    old: u32,
    next: u32,
    changes: &[MemberChange],
) -> Result<()> {
    if loc.side != 0 || loc.page != 0 || layout.tick_width != 20_500_000 {
        return Ok(());
    }
    let at = TICKS * (CELL_BYTES + 8) + usize::from(loc.offset);
    let mut peak = if old == 0 { 0 } else { cells[at] };
    let width = i128::from(layout.tick_width) * rivalt_v03_core::PRICE_QUANTUM;
    let lo = i128::from(loc.offset) * width;
    for change in changes {
        if let Some(p) = change.after {
            require!(p.q > 0, Fault::RiskLayout);
            // Failure to tighten an edge always gives the full tick.
            let index = width
                .checked_mul(p.q)
                .and_then(|span| {
                    p.w.checked_sub(lo.checked_mul(p.q)?)?
                        .checked_mul(256)?
                        .checked_div(span)
                })
                .and_then(|q| u8::try_from(q).ok())
                .unwrap_or(u8::MAX);
            peak = peak.max(index);
        }
    }
    cells[at] = if next == 0 { 0 } else { peak };
    Ok(())
}

pub(crate) fn solvent_edge(view: &AccountView, loc: Location, width: i128) -> Result<i128> {
    require!(
        loc.side == 0 && loc.page == 0 && width == 20_500_000 * rivalt_v03_core::PRICE_QUANTUM,
        Fault::RiskLayout
    );
    let at = 8 + RiskTickPage::INIT_SPACE + TICKS * (CELL_BYTES + 8) + usize::from(loc.offset);
    let bucket = i128::from(view.try_borrow()?[at]);
    Ok(width * i128::from(loc.offset) + ((bucket + 1) * width + 255) / 256)
}
