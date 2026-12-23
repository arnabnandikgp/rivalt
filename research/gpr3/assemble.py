"""Generate a *separate* local-only clearing image from the pinned sources.

Any change in a splice, financial writer set or baseline must be re-reviewed.
No research handler, IDL or account type is linked by the workspace build.
"""
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = "64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"
out = ROOT / "target" / "gpr-bank"
src = out / "programs/clearing/src"
def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)

paths = ["Cargo.toml", "Cargo.lock", "crates", "programs", "tests/fixtures/test-oracle"]
for rel in git("ls-tree","-r","--name-only",BASE,"--",*paths).decode().splitlines():
    dst = out / rel
    dst.parent.mkdir(parents=True,exist_ok=True)
    before = (ROOT/rel).read_bytes()
    if not dst.exists() or dst.read_bytes()!=before:
        dst.write_bytes(before)
if git("diff",BASE,"--",*paths):
    raise RuntimeError("Control sources changed. Reconcile and re-pin before rebuilding.")

def edit(name, pattern, after):
    path = src / (name + ".rs")
    body = path.read_text()
    if body.count(pattern)!=1:
        raise RuntimeError((name,pattern))
    path.write_text(body.replace(pattern,after))

mod = "execution/mod"
take = "execution/takeover"
claims = "execution/settlement"
shutil.copyfile(Path(__file__).with_name("recovery.rs"),src/"execution/recovery.rs")
shutil.copyfile(Path(__file__).with_name("statistics.rs"),src/"execution/statistics.rs")
edit(mod,"mod accounts;","mod accounts;\nmod statistics;\nmod recovery;")
edit("execution/fee_counter","    pub pending_fills: u64,","""    pub pending_fills: u64,
    pub review_delta: i64,
    pub flat_delta: i128,
    pub quantum: i128,""")
edit("contexts","    pub dust_subatoms: u128,\n    pub sequence: u64,","""    pub dust_subatoms: u128,
    pub sequence: u64,
    pub review_offset: i64,
    pub paid_before: i128,
    pub ineligible: bool,
    pub face: i128,
    pub award: i128,
    pub remaining: i128,
    pub outstanding: i128,
    pub extinguished: i128,""")
edit("state","    pub funded_remainder: u64,","""    pub funded_remainder: u64,
    pub historical: bool,""")
# Central fence. In the test market a non-instrumented path can neither change
# the exception count nor create/destroy historical claims. Even unanticipated
# callers go through this guard. Cash-only operations keep release validation.
edit(mod,"    fn apply(&mut self, p: Position) -> Result<()> {","""    fn apply(&mut self, p: Position) -> Result<()> {
        if recovery::enabled(self.market) {
            require!(recovery::class(self.financial()?) == recovery::class(p), Fault::DefaultRestricted);
        }
        self.apply_proven(p)
    }
    fn apply_proven(&mut self, p: Position) -> Result<()> {""")
edit(mod,"self.slot.apply(fill.position)?","self.slot.apply_proven(fill.position)?")
edit("execution/nominees","self.position.core.apply(fill.position)?","self.position.core.apply_proven(fill.position)?")
edit(mod,"    let locations = apply_movements(a, &c.layout, &moves)?;","""    if recovery::enabled(c.market.id) {
        if let Some((_,isolated))=&mut trader.isolated {
            recovery::post(&mut c.fee_counter, &c.risk, isolated, selected.fills.trader.position)?;
        } else {
            recovery::cross(&mut c.fee_counter, trader.slot.financial()?, selected.fills.trader.position)?;
        }
        for (i,m) in nominees.iter_mut().enumerate() {
            if let Some(f) = selected.fills.makers[i] {
                recovery::post(&mut c.fee_counter, &c.risk, &mut m.position, f.position)?;
            }
        }
    }
    let locations = apply_movements(a, &c.layout, &moves)?;""")
# Only this test image changes the takeover account privilege.
edit(take,'#[account(seeds=[b"risk_snap"','#[account(mut,seeds=[b"risk_snap"')
edit(take,"    let (allocation, face, net_draw) = if let Some(mut fund) = insurance {","""    let mut sealed = false;
    let (allocation, face, net_draw) = if recovery::enabled(a.market.id)
        && pages.views.iter().any(|v| *v.address()==key(&[b"fee",&a.market.id.to_le_bytes(),&0u16.to_le_bytes()])) {
        require!(!committed, Fault::Mode);
        let mut fund = insurance.ok_or(Fault::InsuranceLimit)?;
        let result = recovery::seal(a, &mut pages, &mut shard, &mut fund, vault, ledger.shard, valuation, policy, owner_carry)?;
        sealed = true;
        result
    } else if let Some(mut fund) = insurance {""")
edit(take,"    a.position.core.apply(allocation.trader_flat)?;\n    a.receiver_position.core.apply(valuation.receiver_after)?;","""    if sealed {
        a.position.core.apply_proven(allocation.trader_flat)?;
        a.receiver_position.core.apply_proven(valuation.receiver_after)?;
    } else {
        a.position.core.apply(allocation.trader_flat)?;
        a.receiver_position.core.apply(valuation.receiver_after)?;
    }""")
edit(take,"shard.pool_subatoms = u128::try_from(allocation.pool_units).map_err(|_| Fault::Backing)?;","""shard.pool_subatoms = if sealed { 0 } else {
        u128::try_from(allocation.pool_units).map_err(|_| Fault::Backing)?
    };""")
edit(claims,"        let (idx, ip) = load_isolated(&mut a, *c.margin.address(), target, &c.layout, &c.record)?;","""        let (idx, mut ip) = load_isolated(&mut a, *c.margin.address(), target, &c.layout, &c.record)?;
        if recovery::enabled(target) && c.risk.default_epoch == 1 && ip.historical {
            if let Action::Pay {requested,..}=action {
                recovery::convert(&mut a, c, &mut ip,requested)?;
            }
        }""")
edit(claims,"            ip.core.apply(change.after)?;","""            if recovery::enabled(target) && matches!(action, Action::Pay { .. }) {
                if c.risk.default_epoch == 0 {
                    require!(ip.historical && change.after==Position::default(),Fault::Obligation);
                    ip.historical=false;
                }
                ip.core.apply_proven(change.after)?;
            } else {
                ip.core.apply(change.after)?;
            }""")
# Ensure conversion can never persist without consuming the source.
edit(claims,"    if changed {\n        c.record.sequence", """    if recovery::enabled(target) && matches!(action, Action::Pay { .. }) {
        require!(changed && funded, Fault::Obligation);
    }
    if changed {
        c.record.sequence""")
edit(claims, "        advance(&mut sb.sequence)?;", """        if recovery::enabled(target) && sb.face==0 {
            sb.paid_before=sb.paid_before.checked_add(transfer.paid*scale).ok_or(Fault::Arithmetic)?;
        }
        advance(&mut sb.sequence)?;""")
# Collective retirement removes the old generation from the active census.
# The historical source can never satisfy a live witness (page generation mismatch).
collective="execution/collective"
edit(collective, "    a.receiver_position.core.apply(plan.receiver_after)?;", """    if recovery::enabled(market) {
        let s=&mut funds.settlement;
        if !a.receiver_position.core.clear() || draw>0 || held.refund_units!=0 || bounds.deficit!=0 {
            s.ineligible=true;
        }
        s.review_offset=s.review_offset.checked_add(1-i64::from(cell.members)).ok_or(Fault::Arithmetic)?;
    }
    a.receiver_position.core.apply_proven(plan.receiver_after)?;""")
edit(collective, "    a.position.core.apply(Position::default())?;", "    a.position.core.apply_proven(Position::default())?;")
# Preserve all normal covered closures. The optimized certificate declines
# unsupported histories in this market. ADL and ordinary insurance remain usable.
edit(take, """        a.position.core.apply(allocation.trader_flat)?;
        a.receiver_position.core.apply(valuation.receiver_after)?;""",
"""        if recovery::enabled(a.market.id) { shard.ineligible = true; }
        a.position.core.apply_proven(allocation.trader_flat)?;
        a.receiver_position.core.apply_proven(valuation.receiver_after)?;""")
for file, row in [
    ("execution/insurance","a.position.core.apply(empty)?;"),
    ("execution/adl","a.position.core.apply(Position::default())?;"),
]:
    edit(file,row,"if recovery::enabled(a.market.id) { a.settlement.ineligible = true; }\n    "+row.replace(".apply(", ".apply_proven("))
edit("execution/adl","a.opposite_position.core.apply(plan.opposite_after)?;", "a.opposite_position.core.apply_proven(plan.opposite_after)?;")
print("Isolated overlay", out)
