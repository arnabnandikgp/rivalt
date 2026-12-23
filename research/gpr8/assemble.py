"""Build only the isolated bank. Never patch the release workspace."""

from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
base = runpy.run_path(str(here.parent / "gpr7/assemble.py"))
edit, claims = base["edit"], base["claims"]
group = "execution/collective"
edit(
    base["module"],
    "const DEBIT: Location =",
    (here / "wave.rs").read_text() + "\nconst DEBIT: Location =",
)
edit(
    claims,
    "    pub seal_price: i128,",
    """    pub group_members: u32,
    pub group_lots: i128,
    pub group_gap: i128,
    pub seal_price: i128,""",
)
edit(
    claims,
    "    remaining.finish()?;",
    """    if recovery::enabled(c.market.id) && epoch==2 && c.layout.shards==2 {
        recovery::observe_wave(&mut remaining,c,market.price,market.index)?;
    }
    remaining.finish()?;""",
)
edit(
    group,
    "    accounts.finish()?;",
    """    if recovery::enabled(market) && a.risk.default_epoch!=0 {
        require!(a.risk.default_epoch==1 && a.layout.tick_width==20_500_000
            && a.layout.shards==2 && origin.generation==2 && origin.side==0
            && origin.page_id==0 && origin.offset==3 && snapshot.index==0
            && snapshot.price==55*SCALE,Fault::DefaultRestricted);
        recovery::debit_seal(&mut accounts,*funds.domain.address(),market)?;
    }
    accounts.finish()?;""",
)
edit(
    group,
    "require!(a.risk.default_epoch==0,Fault::DefaultRestricted); funds.settlement.ineligible",
    "funds.settlement.ineligible",
)
edit(
    group,
    "    let rec = &a.record;",
    """    if recovery::enabled(r.market) && r.origin.generation==2 && a.record.cohort_generation==1 {
        require!(r.width==205*SCALE/10 && a.margin.kind==0,Fault::RiskLayout);
        recovery::debit_before_receipt(&mut extras,r.domain,r.market,&mut a.position,&mut a.record)?;
    }
    let rec = &a.record;""",
)
