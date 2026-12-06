"""Materialize the research-only clearing build without editing release sources or the SDK."""
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / ".local/r025/source"
OUT.mkdir(parents=True, exist_ok=True)
for path in ["Cargo.toml", "Cargo.lock"]:
    shutil.copyfile(ROOT / path, OUT / path)
for path in ["programs/clearing", "programs/maker", "crates/financial-core", "crates/maker-interface",
             "tests/fixtures/test-oracle", "research/r02/phase3"]:
    (OUT / path).mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / path / "Cargo.toml", OUT / path / "Cargo.toml")
    shutil.copytree(ROOT / path / "src", OUT / path / "src", dirs_exist_ok=True)
for path in ["research.rs", "surfaces.rs"]:
    shutil.copyfile(HERE / path, OUT / "programs/clearing/src/execution" / path)

def replace(path, before, after, count=1):
    file = OUT / path
    source = file.read_text()
    assert source.count(before) == count, (path, before)
    file.write_text(source.replace(before, after))

replace("Cargo.toml", 'resolver = "2"', 'exclude = ["research/r02/phase3"]\nresolver = "2"')
replace("programs/clearing/Cargo.toml", "[dependencies]", '[dependencies]\nr02-admission = { path = "../../research/r02/phase3" }')
replace("Cargo.lock", 'name = "rivalt-v03-clearing"', 'name = "r02-admission"\nversion = "0.1.0"\ndependencies = ["rivalt-v03-core"]\n\n[[package]]\nname = "rivalt-v03-clearing"')
replace("Cargo.lock", '"maker-interface",\n "rivalt-v03-core",', '"maker-interface",\n "r02-admission",\n "rivalt-v03-core",')
lib = "programs/clearing/src/lib.rs"
replace(lib, "mod execution;", "mod execution;\npub use execution::research::ResearchMenu;\npub use execution::surfaces::*;")
replace(lib, "    pub fn execute_best(", """    pub fn research_execute_menu(ctx: &mut Context<ExecuteMarket>, intent: RouteIntent, menu: ResearchMenu) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents"), Fault::Profile);
        execution::research::execute(ctx, intent, menu)
    }
""" + (HERE / "entrypoints.rs").read_text() + "    pub fn execute_best(")
module = "programs/clearing/src/execution/mod.rs"
replace(module, "mod nominees;", "mod nominees;\npub(crate) mod research;\npub(crate) mod surfaces;")
signature = "fn run_order(" + (OUT / module).read_text().split("fn run_order(", 1)[1].split("    let now", 1)[0]
replace(module, signature, signature + """    run_order_inner(a, c, intent, explicit, signer, stored, None)
}
""" + signature.replace("fn run_order(", "fn run_order_inner(").replace(") -> Result", "    menu: Option<&ResearchMenu>,\n) -> Result"))
replace(module, "&mut nominees, stored)", "&mut nominees, stored, menu)", 3)
replace(module, "nominees: &mut [Box<Nominee>],\n    stored: Option<resting::LiveOrder>,", "nominees: &mut [Box<Nominee>],\n    stored: Option<resting::LiveOrder>,\n    menu: Option<&ResearchMenu>,")
replace(module, "let selected = choose::<N>(c, intent, explicit, now, &trader, nominees, chunk)?;", """let mut origins = [None; 3];
    let selected = match menu {
        Some(menu) => research::select::<N>(a, c, intent, now, &trader, nominees, menu, &mut origins)?,
        None => choose::<N>(c, intent, explicit, now, &trader, nominees, chunk)?,
    };""")
replace(module, "if lots[i] != 0 {", "if lots[i] != 0 && menu.is_none() {")
replace(module, "    emit!(RouteExecuted {", """    if menu.is_some() {
        emit!(research::MenuCommitted { trader: c.record.financial, nonce: intent.nonce, lots, gross });
    }
    emit!(RouteExecuted {""")
# Let both policies use the release ordering, including the final quantity tie-break.
replace("crates/maker-interface/src/routing.rs", "    fn better(self,", "    pub fn better(self,")
selection = "programs/clearing/src/selection.rs"
replace(selection,"pub(crate) fn select_chunk", "#[inline(never)]\npub(crate) fn select_chunk")
replace(selection, "    let evaluate = |lots:", """    if chunk.is_none() && matches!(limits.execution, Execution::Best) {
        return cached_best(market, maker_stress_bps, limits, trader, makers, books, curves);
    }
    let evaluate = |lots:""")
replace(selection, "#[cfg(test)]", (HERE / "strict.rs").read_text() + "\n#[cfg(test)]")
replace(module,"price_sequence: m.publication.1.sequence,", "price_sequence: origins[i].map_or(m.publication.1.sequence, |v| v.0),")
replace(module,"structural_epoch: m.publication.0.structural_epoch,", "structural_epoch: origins[i].map_or(m.publication.0.structural_epoch, |v| v.1),")
replace("programs/clearing/Cargo.toml", "[dependencies]", '[dependencies]\nsolana-msg = "=3.1.0"')
lock=OUT/"Cargo.lock"
parts=lock.read_text().split('name = "rivalt-v03-clearing"',1)
parts[1]=parts[1].replace(' "solana-instruction",',' "solana-instruction",\n "solana-msg",',1)
lock.write_text('name = "rivalt-v03-clearing"'.join(parts))
for hook,label in [('let snap = if cfg!', 'start'), ('match intent.candidates.len()', 'loaded'),
                   ('let locations = apply_movements', 'risk-planned'),('trader.commit(a, c,', 'membership-written'),
                   ('    if menu.is_some() {\n        emit!', 'committed')]:
    replace(module,hook,'if menu.is_some() { research::meter("R025 '+label+'"); }\n    '+hook)
print(OUT)
