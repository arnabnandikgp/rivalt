"""Second image for the active-side scaling experiment only."""
from pathlib import Path
import runpy

g = runpy.run_path(str(Path(__file__).with_name("assemble.py")))
edit, src, claims = (g[k] for k in ("edit","src","claims"))
recovery = "execution/recovery"
mod = "execution/mod"
edit("execution/fee_counter","    pub quantum: i128,", """    pub quantum: i128,
    pub shorts: i64,
    pub prices: i128,
    pub low: i128,
    pub high: i128,
    pub step: i128,""")
edit(claims,"    pub seal_price: i128,", "    pub band_generation:u64,\n    pub seal_price:i128,")
edit(recovery,"    let prior = source.core.financial()?;", """    let prior = source.core.financial()?;
    band_post(counter,prior,next)?;""")
edit(recovery, "    live: Vec<RowCut>,","    live: Vec<RowCut>,\n    band:Band,")
edit(recovery, "    let mut count = shard.review_offset;", """    let mut band=Band::default();
    let mut count = shard.review_offset;""")
edit(recovery, "        quantum = gcd(quantum, stripe.quantum);", """        quantum = gcd(quantum, stripe.quantum);
        band.merge(&stripe)?;""")
body = (src/"execution/recovery.rs").read_text()
edit(recovery,body[body.index("    let mut cut = Cut {"):body.index("    Ok(cut)")],"""    // Every nonempty row other than the borrower must be a clean
    // one-lot short in the same current generation of this physical cell.
    require!(face==0 && a.risk.default_epoch==1 && shard.review_offset==0
        && snap.index==0 && band.low>snap.price && band.rows>1
        && count-1==band.rows && a.position.core.q==band.rows && deficit>0,Fault::Obligation);
    let face=band.prices.checked_sub(snap.price.checked_mul(i128::from(band.rows)).ok_or(Fault::Arithmetic)?).ok_or(Fault::Arithmetic)?;
    let cut=Cut{flat:0,quantum,face,collected:0,live:Vec::new(),band};
""")
edit(recovery,"    for row in &cut.live {","    rebase(a,accounts,&cut,&mut receipt,snap,divisor)?;\n    for row in &cut.live {")
edit(mod,"recovery::class(self.financial()?) == recovery::class(p)", "self.financial()?==p")
edit("execution/collective","require!(a.risk.default_epoch==0,Fault::DefaultRestricted);",
     "funds.settlement.ineligible = true;")
edit("ticks","fn read_cell(","pub(crate) fn read_cell(")
edit("ticks","/// Authenticate the complete historical source without enumerating individual members.", """
/// Revalue a whole active generation without deleting its exposure. No receipt
/// of liquidation exists. The old generation alone cannot authorize a new action.
pub(crate) fn adjust_band(view:&mut AccountView,layout:&RiskLayout,loc:Location,old:Cohort,loss:i128)->Result<()> {
    use anchor_lang::BorshConfig;
    let (_,current)=read_cell(view,layout,0,loc)?;
    require!(current==old && view.is_writable() && loss>0,Fault::StaleMembership);
    let mut next=old;
    next.generation=old.generation.checked_add(1).ok_or(Fault::Arithmetic)?;
    next.w=old.w.checked_add(loss).ok_or(Fault::Arithmetic)?;
    let at=8+RiskTickPage::INIT_SPACE+usize::from(loc.offset)*CELL_BYTES;
    <Cohort as SchemaWrite<BorshConfig>>::write(&mut view.try_borrow_mut()?[at..at+CELL_BYTES],&next).map_err(|_|Fault::RiskLayout)?;
    Ok(())
}

/// Authenticate the complete historical source without enumerating individual members.""")
edit(claims, "    let mut rows = Vec::new();\n    let mut isolated", """    if recovery::enabled(target) && c.risk.default_epoch==1 && c.margin.mode==0 && matches!(action,Action::Collect) {
        return recovery::project(&mut a,c);
    }
    let mut rows = Vec::new();
    let mut isolated""")
with (src/"execution/recovery.rs").open("a") as f:
    f.write(Path(__file__).with_name("band.rs").read_text())
