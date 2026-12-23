"""Only assemble a disposable fresh-bank experiment. No workspace feature switch."""
import runpy
from pathlib import Path

here = Path(__file__).resolve().parent
g = runpy.run_path(str(here.parent / "gpr3/assemble.py"))
edit, src, take, claims = (g[k] for k in ("edit", "src", "take", "claims"))
dest = src / "execution/recovery.rs"
old = dest.read_text()
# Keep the exact stripe authentication and classification of the GPR3 control.
prefix = old[old.index("use super::insurance"):old.index("pub(super) fn post(")]
census = old[old.index("    let market = *a.market"):old.index("    require!(\n        !shard.ineligible")]
dest.write_text(prefix + (here/"cutoff.rs").read_text().replace("    // LOAD_STRIPES", census))
edit("state", "    pub historical: bool,", """    pub historical: bool,
    pub credit_epoch: u64,
    pub reserved_face: i128,
    pub locked_units: i128,""")
edit(claims, "    pub deficit: i128,\n}\n#[event]", """    pub deficit: i128,
    pub seal_price: i128,
    pub seal_index: i128,
    pub face: i128,
    pub budget: i128,
    pub outstanding: i128,
    pub remaining: i128,
}
#[event]""")
edit(take, "    let mut sealed = false;", """    let mut sealed = false;
    let mut extra_cash = 0u64;
    if recovery::enabled(a.market.id) {
        require!(!a.position.historical && !a.receiver_position.historical, Fault::DefaultRestricted);
    }""")
edit(take, "ledger.shard, valuation, policy, owner_carry)?;", "ledger.shard, valuation, policy, owner_carry, snapshot, &mut extra_cash)?;")
edit(take, "    let cash = a.position.cash;", "    let cash = a.position.cash;\n    let collected = cash.checked_add(extra_cash).ok_or(Fault::Arithmetic)?;")
for line in ["(i128::from(cash) - i128::from(credit)) * scale + face",
             "i128::from(ledger.settlement_atoms) + i128::from(cash)", ".checked_sub(cash)"]:
    edit(take, line, line.replace("cash","collected"))
edit(claims,"if recovery::enabled(target) && c.risk.default_epoch == 1 && ip.historical {",
"""if recovery::enabled(target) && ip.historical && ip.credit_epoch<=c.risk.default_epoch {
            require!(matches!(action,Action::Pay{..}),Fault::DefaultRestricted);""")
edit(claims,"if c.risk.default_epoch == 0 {","if ip.historical {")
edit(claims,"ip.historical=false;", "ip.historical=false;\n                    ip.credit_epoch=0;")
edit(claims, "    minimum: u64,\n) -> Result<Vec<Change>>", "    minimum: u64,\n    converted:bool,\n) -> Result<Vec<Change>>")
edit(claims, "if recovery::enabled(target) && sb.face==0 {", "if recovery::enabled(target) && !converted {")
edit(claims, "    let snap = match action {", """    let mut converted=false;
    let protected_only=recovery::enabled(target) && c.risk.settlement_status==1 && c.risk.default_epoch>1 && c.margin.mode==0;
    let snap = match action {""")
edit(claims,"            c.risk.ordinary_snapshot(now, c.market_state.revision)?",
"""            if protected_only {
                c.risk.current_snapshot(now, c.market_state.revision)?
            } else { c.risk.ordinary_snapshot(now, c.market_state.revision)? }""")
edit(claims, "        if recovery::enabled(target) && ip.historical && ip.credit_epoch<=c.risk.default_epoch {",
"""        if protected_only && matches!(action,Action::Pay{..}) {
            require!(ip.historical && ip.credit_epoch<c.risk.default_epoch,Fault::DefaultRestricted);
        }
        if recovery::enabled(target) && ip.historical && ip.credit_epoch<=c.risk.default_epoch {""")
edit(claims,"recovery::convert(&mut a, c, &mut ip,requested)?;", "recovery::convert(&mut a, c, &mut ip,requested)?;\n                converted=true;")
edit(claims,"pay(&mut a, c, cash, &rows, requested, minimum)?","pay(&mut a, c, cash, &rows, requested, minimum, converted)?")
edit("execution/collective","        let s=&mut funds.settlement;", """        require!(a.risk.default_epoch==0,Fault::DefaultRestricted);
        let s=&mut funds.settlement;""")
# Partial active claims cannot be spent through uninstrumented transitions.
edit("execution/adl", "if recovery::enabled(a.market.id) { a.settlement.ineligible = true; }",
     "if recovery::enabled(a.market.id) { require!(!a.position.historical && !a.opposite_position.historical, Fault::DefaultRestricted); a.settlement.ineligible = true; }")
edit("execution/insurance", "if recovery::enabled(a.market.id) { a.settlement.ineligible = true; }",
     "if recovery::enabled(a.market.id) { require!(!a.position.historical, Fault::DefaultRestricted); a.settlement.ineligible = true; }")
