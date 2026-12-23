"""Generate the GPR9 bank in target only. Refuse ambiguous edits."""

from pathlib import Path
import runpy
import os

here = Path(__file__).resolve().parent
g = runpy.run_path(str(here.parent / "gpr8/assemble.py"))
edit = g["edit"]
collect = g["group"]
claims = g["claims"]
recovery = "execution/recovery"
take = "execution/takeover"
edit(
    claims,
    "    pub group_members: u32,",
    """    pub redeemed: i128,
    pub progress_step: u8,
    pub finished_members: u64,
    pub finished_lots: i128,
    pub resources: i128,
    pub wave_receiver: Address,
    pub group_members: u32,""",
)
edit(
    recovery,
    "    ip.core.trading = net;",
    """    receipt.redeemed=receipt.redeemed.checked_add(net).ok_or(Fault::Arithmetic)?;
    require!(receipt.redeemed<=receipt.budget,Fault::Backing);
    accounts.write(idx,&receipt)?;
    ip.core.trading = net;""",
)
edit(
    recovery,
    "fn clean(p: Position) -> bool {",
    (here / "steps.rs").read_text() + "\nfn clean(p: Position) -> bool {",
)
edit(
    collect,
    "impl ReceiptResources {",
    (here / "reopen.rs").read_text() + "\nimpl ReceiptResources {",
)
edit(
    "lib",
    "    pub fn initialize_insurance_journal(",
    """    pub fn reconcile_wave(ctx:&mut Context<ReconcileWave>,revision:u64,sequence:u64)->Result<()>{
        require!(cfg!(feature="local-cohort-pages"),Fault::Profile);
        execution::collective::reconcile(ctx,revision,sequence)
    }
    pub fn initialize_insurance_journal(""",
)
# Only the proved, strictly negative subset may use the pending path.
edit(
    collect,
    "    let funds = &mut a.funds;",
    """    let funds = &mut a.funds;
    let pending=recovery::enabled(funds.market.id) && a.risk.default_epoch==2
        && a.risk.settlement_status==1 && a.risk.has_isolated_default() && a.risk.cross_holds==0;""",
)
edit(
    collect,
    "a.risk.settlement_status == 0 && a.risk.risk_policy_version == policy_revision",
    "(a.risk.settlement_status == 0 || pending) && a.risk.risk_policy_version == policy_revision",
)
edit(
    collect,
    "    let (plan, journal) = Closure::plan(",
    """    let (plan,journal) = if pending {
        require!(origin.side==0 && origin.page_id==0 && origin.offset==3
            && origin.generation==2 && cell.q>0 && a.layout.shards==2 && a.layout.tick_width==20_500_000
            && snapshot.price.checked_sub(snapshot.index).ok_or(Fault::Arithmetic)?<3*width,
            Fault::DefaultRestricted);
        // Use the release reserve and receiver primitives. The ordinary
        // Closure::plan rejects pending markets, so never pass a fake policy.
        let (receipt,delta)=Receipt::commit(funded_cell(cell),3*width,4*width,snapshot,pool_before,
            funds.insurance.funded.into()).map_err(|_|Fault::InsuranceLimit)?;
        require!(receipt.bounds().exact_deficit && receipt.bounds().claims==0
            && receipt.reserves().refund_units==0 && receipt.bounds().deficit>0,Fault::Backing);
        let receiver_after=receiver.accept(market,snapshot,cell.q,a.receiver_position.fraction().into())
            .map_err(|_|Fault::Capacity)?;
        recovery::advance_wave(&mut accounts,*funds.domain.address(),&a.risk,origin.risk_shard as u8,None,
            *a.receiver_position.address(),cell.members,cell.q,delta.resources)?;
        (Closure{origin:origin.origin(market),snapshot,receiver_after,receipt,width},delta)
    } else { Closure::plan(""",
)
edit(
    collect,
    "    })?;\n    let movement = Movement::plan(",
    "    })? };\n    let movement = Movement::plan(",
)
edit(
    collect,
    "require!(a.risk.default_epoch==1 && a.layout.tick_width==20_500_000",
    "require!(pending || (a.risk.default_epoch==1 && a.layout.tick_width==20_500_000",
)
edit(
    collect,
    "&& snapshot.price==55*SCALE,Fault::DefaultRestricted);",
    "&& snapshot.price==55*SCALE),Fault::DefaultRestricted);",
)
edit(
    collect,
    "s.review_offset.checked_add(1-i64::from(cell.members))",
    "s.review_offset.checked_add(i64::from(a.receiver_position.core.clear())-i64::from(cell.members))",
)
edit(
    take,
    "    pages.finish()?;\n    let locations = apply_movements",
    """    if recovery::enabled(a.market.id) && a.risk.default_epoch==2 && a.risk.settlement_status==1 {
        require!(committed && !sealed && face>0 && credit==0 && allocation.trader_flat==Position::default()
            && a.position.fraction()==0 && !a.receiver_position.core.clear(),Fault::DefaultRestricted);
        recovery::advance_wave(&mut pages,*a.domain.address(),&a.risk,2,Some((*a.position.address(),guard.generation)),
            *a.receiver_position.address(),1,i128::from(a.position.core.q),
            allocation.pool_units.checked_sub(pool).ok_or(Fault::Arithmetic)?)?;
        shard.review_offset=shard.review_offset.checked_sub(1).ok_or(Fault::Arithmetic)?;
    }
    pages.finish()?;
    let locations = apply_movements""",
)


# Compare one more precisely bounded branch with the transfer-only control.
if os.environ.get("RIVALT_GPR9_REBOUND") in ("1", "2"):
    edit(
        collect,
        "// A census of current",
        (here / "rebound.rs").read_text() + "\n// A census of current",
    )
    edit(
        collect,
        "    // Only page zero",
        """    let mut untreated=(0u64,0i128);
    // Only page zero""",
    )
    edit(
        collect,
        "if side == 0 && offset == 3 {",
        """if side == 0 && offset == 3 && c.evidence.progress_step==0 {
                    require!(cell.generation==2 && cell.members>0,Fault::StaleMembership);
                    untreated.0+=u64::from(cell.members);
                    untreated.1=untreated.1.checked_add(cell.q).ok_or(Fault::Arithmetic)?;
                } else if side == 0 && offset == 3 {""",
    )
    edit(
        collect,
        "    Ok((count, q, t))",
        """    if c.evidence.progress_step==0 {
        require!(untreated==(u64::from(c.evidence.group_members),c.evidence.group_lots),Fault::DefaultRestricted);
    }
    Ok((count, q, t))""",
    )
    edit(
        collect,
        "        e.progress_step == 3",
        "        e.progress_step == 0 || e.progress_step == 3",
    )
    edit(
        collect,
        "    let expected = census(",
        """    if e.progress_step==0 { review_open_source(&mut accounts,a,snap)?; }
    let expected = census(""",
    )

# A fresh layout in a third disposable bank. Existing pages cannot opt in.
if os.environ.get("RIVALT_GPR9_REBOUND") == "2":
    edit("ticks", "        8 * TICKS", "        9 * TICKS")
    edit(
        "ticks",
        "/// Commit the net change",
        (here / "envelope.rs").read_text() + "\n/// Commit the net change",
    )
    edit(
        "ticks",
        "    let cell = &mut cells[start..start + CELL_BYTES];",
        """    record_edge(cells,layout,location,old.members,next.members,changes)?;
    let cell = &mut cells[start..start + CELL_BYTES];""",
    )
    edit(
        collect,
        "                    x >= lo + width",
        "                    x >= ticks::solvent_edge(&a.views[k],loc,width)?",
    )
