"""Specialize the disposable GPR5 fresh-bank image to whole-loss cells."""
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
parent = runpy.run_path(str(here.parent / "gpr5/assemble.py"))
src, edit = parent["src"], parent["edit"]
module = "execution/recovery"
# Keep GPR5's authenticated census, assignment, policy, transfer and payout.
# Switch the group side, replace its arithmetic, and retain holder validation.
body = (src / (module+".rs")).read_text()
old = body[body.index("// A sufficient class, independent"):]
assignment = old[old.index("// Amounts moved"):old.index("// Apply the same affine")]
checks = old[old.index("    let r = &mut c.record;"):old.index("    let gross = p.open")]
prior = "            && receipt.budget.checked_mul(2) == Some(receipt.face)"
template = (here / "loss.rs").read_text()
slot = "    // AUTHENTICATE_HOLDER"
if checks.count(prior) != 1 or template.count(slot) != 1:
    raise ValueError("GPR5 holder validation or insertion point changed")
checks = checks.replace(prior,
    "            && receipt.face > receipt.budget && valid_snapshot(receipt.seal_price,receipt.seal_index)")
fresh = template.replace(slot, checks)
edit(module, old, assignment+fresh)
edit(module, "r.side != 1 || r.page_id != 0 || r.offset != 0",
     "r.side != FIRST.side || r.page_id != FIRST.page || r.offset != FIRST.offset")
edit(module, "apply_groups(accounts,a,&cut,&receipt)?;", "apply_groups(accounts,a,&cut)?;")
# Cash is removed once from the aggregate. W, q and members must remain fixed.
edit("ticks", "    next.w=old.w.checked_add(loss).ok_or(Fault::Arithmetic)?;",
     """    let debit=u128::try_from(loss).map_err(|_|Fault::Arithmetic)?;
    next.cash=old.cash.checked_sub(debit).ok_or(Fault::Backing)?;""")
