"""Generate in target only. Keep all earlier builds independently reproducible."""

from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
g = runpy.run_path(str(here.parent / "gpr5/assemble.py"))
src, edit, module, claims = (g[k] for k in ("src", "edit", "r", "claims"))
old = (here.parent / "gpr5/groups.rs").read_text()
assign = old[old.index("// Amounts moved") : old.index("// Apply the same affine")]
checks = old[old.index("    let r = &mut c.record;") : old.index("    let gross = p.open")]
checks = checks.replace(
    "receipt.budget.checked_mul(2) == Some(receipt.face)",
    """receipt.face.checked_mul(3)==Some(receipt.budget.checked_mul(4).ok_or(Fault::Arithmetic)?)
            && receipt.seal_index==0 && receipt.seal_price==88*SCALE
            && c.layout.tick_width==20_500_000 && ip.fraction()==0""",
)
checks = checks.replace("Some(FIRST)", "Some(if p.q>0 {DEBIT} else {GAIN})")
template = (here / "mixed.rs").read_text()
if (
    "Some(FIRST)" in checks
    or "receipt.seal_price" not in checks
    or template.count("// AUTHENTICATE_HOLDER") != 1
):
    raise ValueError("unexpected holder validation")
edit(module, old, assign + template.replace("    // AUTHENTICATE_HOLDER", checks))
edit(
    module,
    "    let mut net = i128::from(a.position.core.q);",
    "    let mut wallets=0i64;\n    let mut net = i128::from(a.position.core.q);",
)
edit(
    module,
    "        let r: ExecutionRecord = accounts.read(j)?;",
    """        let r: ExecutionRecord = accounts.read(j)?;
        if r.cross==1 {
            require!(wallets==0,Fault::Obligation);
            wallets+=1;
            let q=one_wallet(a,accounts,j,r,snap,&mut cut)?;
            net=net.checked_add(q).ok_or(Fault::Arithmetic)?;
            continue;
        }""",
)
edit(
    module, "r.side != 1 || r.page_id != 0 || r.offset != 0", "!covered(r.side,r.page_id,r.offset)"
)
edit(
    module,
    "let omitted = count - 1 - cut.live.len() as i64;",
    """require!(wallets==1,Fault::IncompletePortfolio);
    let omitted = count - 1 - wallets - cut.live.len() as i64;""",
)
# Keep the actual auxiliary whole-atom count in sync with exact units.
edit(
    "ticks",
    "pub(crate) fn apply_recovery(",
    """pub(crate) fn recovery_atoms(view:&AccountView, loc:Location)->Result<u64>{
    let n=8+RiskTickPage::INIT_SPACE+TICKS*CELL_BYTES+usize::from(loc.offset)*8;
    Ok(u64::from_le_bytes(view.try_borrow()?[n..n+8].try_into().map_err(|_|Fault::RiskLayout)?))
}

pub(crate) fn apply_recovery(""",
)
edit(
    "ticks",
    "    next.w=old.w.checked_add(loss).ok_or(Fault::Arithmetic)?;",
    """    if old.q>0 {
        require!(loss%rivalt_v03_core::SCALE==0,Fault::Arithmetic);
        let atoms=recovery_atoms(view,loc)?
            .checked_sub(u64::try_from(loss/rivalt_v03_core::SCALE).map_err(|_|Fault::Arithmetic)?)
            .ok_or(Fault::Backing)?;
        let n=8+RiskTickPage::INIT_SPACE+TICKS*CELL_BYTES+usize::from(loc.offset)*8;
        view.try_borrow_mut()?[n..n+8].copy_from_slice(&atoms.to_le_bytes());
        next.cash=old.cash.checked_sub(u128::try_from(loss).map_err(|_|Fault::Arithmetic)?).ok_or(Fault::Backing)?;
    } else {
        next.w=old.w.checked_add(loss).ok_or(Fault::Arithmetic)?;
    }""",
)
edit(
    claims,
    "c.layout.shards==2 && c.risk.default_epoch==1 && c.margin.mode==0",
    "c.layout.shards==2 && c.risk.default_epoch>=1 && c.margin.mode==0",
)
