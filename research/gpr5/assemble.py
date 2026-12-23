"""Fork only the local GPR4 explicit image. Never link into the release."""
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
base = runpy.run_path(str(here.parent / "gpr4/assemble.py"))
src, edit, claims = (base[k] for k in ("src", "edit", "claims"))
r = "execution/recovery"
edit("execution/fee_counter", "    pub quantum: i128,", """    pub quantum: i128,
    pub clean_delta: i64,""")
edit(r, "One tagged open award per position.", "One protected total per source, across multiple events.")
edit(r, "    let prior = source.core.financial()?;", """    let prior = source.core.financial()?;
    counter.clean_delta = counter.clean_delta.checked_add(delta(clean(prior),clean(next))).ok_or(Fault::Arithmetic)?;""")
edit(r, "    live: Vec<RowCut>,", """    live: Vec<RowCut>,
    groups: Vec<(u16, usize, ticks::Cohort, i128)>,""")
edit(r, "        live: Vec::new(),","        live: Vec::new(),\n        groups: Vec::new(),")
edit(r, "    let mut count = shard.review_offset;", """    let mut clean_rows = 0i64;
    let mut count = shard.review_offset;""")
edit(r, "        quantum = gcd(quantum, stripe.quantum);", """        quantum = gcd(quantum, stripe.quantum);
        clean_rows = clean_rows.checked_add(stripe.clean_delta).ok_or(Fault::Arithmetic)?;""")
edit(r, "                && !ip.historical", """                && (!ip.historical || (ip.reserved_face > 0 && ip.credit_epoch < a.risk.default_epoch))""")
edit(r, "                && p.trading == 0", """                && p.trading == ip.reserved_face""")
edit(r, "        let gain = p.open(snap.price)", """        if grouped(a) {
            require!(r.side != 1 || r.page_id != 0 || r.offset != 0, Fault::Obligation);
            clean_rows -= i64::from(clean(p));
        }
        let gain = p.open(snap.price)""")
edit(r, "    require!(\n        cut.live.len() as i64 + 1 == count && net == 0 && cut.face > 0,", """    let omitted = count - 1 - cut.live.len() as i64;
    let grouped_q = summarize(a, accounts, &mut cut, omitted, clean_rows, snap)?;
    require!(
        net.checked_add(grouped_q)==Some(0) && cut.face > 0,""")
edit(r, "    receipt: &DefaultCase,", "    receipt: &mut DefaultCase,")
edit(r, """        next.trading = exact(receipt.face, receipt.budget, row.gain).ok_or(Fault::Obligation)?;
        require!(next.trading % SCALE == 0, Fault::Obligation);
        ip.historical = true;
        ip.credit_epoch = receipt.epoch;
        ip.reserved_face = row.gain;
        ip.locked_units = next.trading;""", """        let award = assign(receipt, row.gain)?;
        next.trading = next.trading.checked_add(award).ok_or(Fault::Arithmetic)?;
        ip.historical = true;
        ip.credit_epoch = receipt.epoch;
        // The laboratory suffix now stores source-owned reserve, never gross face.
        ip.reserved_face = next.trading;
        ip.locked_units = ip.locked_units.checked_add(award).ok_or(Fault::Arithmetic)?;""")
edit(r, """    for row in &cut.live {
        apply_cut(a, accounts, snap, &receipt, row)?;""", """    apply_groups(accounts,a,&cut,&receipt)?;
    for row in &cut.live {
        apply_cut(a, accounts, snap, &mut receipt, row)?;""")
body = (src/(r+".rs")).read_text()
edit(r, body[body.index("    let raw = if ip.reserved_face"):body.index("    let (i, mut shard) = withdrawal")], """    let net = if ip.reserved_face > 0 {
        require!(ip.reserved_face == trading && receipt.budget > 0, Fault::Backing);
        trading
    } else {
        let net = assign(&mut receipt, trading)?;
        accounts.write(idx, &receipt)?;
        net
    };
    require!(i128::from(requested) * SCALE == net, Fault::Obligation);
""")
edit("execution/mod","recovery::class(self.financial()?) == recovery::class(p)", "self.financial()? == p")
edit("execution/collective","require!(a.risk.default_epoch==0,Fault::DefaultRestricted);",
     "require!(a.risk.default_epoch==0,Fault::DefaultRestricted); funds.settlement.ineligible = true;")
edit("ticks","fn read_cell(","pub(crate) fn read_cell(")
edit("ticks","/// Authenticate the complete historical source without enumerating individual members.", """
pub(crate) fn apply_recovery(view:&mut AccountView,layout:&RiskLayout,shard:u16,
    loc:Location,old:Cohort,loss:i128)->Result<()> {
    use anchor_lang::BorshConfig;
    let (_,current)=read_cell(view,layout,shard,loc)?;
    require!(current==old && view.is_writable() && loss>0,Fault::StaleMembership);
    let mut next=old;
    next.generation=old.generation.checked_add(1).ok_or(Fault::Arithmetic)?;
    next.w=old.w.checked_add(loss).ok_or(Fault::Arithmetic)?;
    let at=8+RiskTickPage::INIT_SPACE+usize::from(loc.offset)*CELL_BYTES;
    <Cohort as SchemaWrite<BorshConfig>>::write(&mut view.try_borrow_mut()?[at..at+CELL_BYTES],&next).map_err(|_|Fault::RiskLayout)?;
    Ok(())
}

/// Authenticate the complete historical source without enumerating individual members.""")
edit(claims, "    let mut rows = Vec::new();\n    let mut isolated", """    if recovery::enabled(target) && c.layout.shards==2 && c.risk.default_epoch==1 && c.margin.mode==0 && matches!(action,Action::Collect) {
        return recovery::project(&mut a,c);
    }
    let mut rows = Vec::new();
    let mut isolated""")
with (src/"execution/recovery.rs").open("a") as f:
    f.write((here/"groups.rs").read_text())
