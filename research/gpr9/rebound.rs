// Optional second experiment. Current facts may resolve the recorded case
// without liquidation. An unchanged observation alone never authorizes release.
#[inline(never)]
fn review_open_source(a: &mut Accounts, c: &ReconcileWave, s: Snapshot) -> Result<()> {
    let e = &c.evidence;
    require!(
        e.progress_step == 0
            && e.finished_members == 0
            && e.finished_lots == 0
            && e.resources == 0
            && e.q > 0
            && e.group_lots > 0
            && e.deficit > 0,
        Fault::DefaultRestricted
    );
    let k = a.witness(e.position, Fault::DefaultEvidenceRequired)?;
    let p: Isolated = a.read(k)?;
    require!(
        p.version == VERSION
            && p.closed == 0
            && !p.historical
            && p.core.market == e.market
            && p.core.generation == e.generation
            && p.core.q == e.q
            && p.core.reservations == 0
            && !p.core.has_orders(),
        Fault::DefaultEvidenceRequired
    );
    let health = rivalt_v03_core::risk::portfolio_funded(
        p.funded_units()?,
        0,
        &[(e.market, p.core.financial()?, s)],
    )
    .map_err(|_| Fault::Arithmetic)?;
    require!(health.equity >= 0, Fault::DefaultRestricted);
    Ok(())
}
