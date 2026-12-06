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
replace(module, "    let chunk = stored.as_ref()", "    let chunk = stored.as_ref()")
replace(module, "    let chunk = stored", "    let chunk = stored")
replace(module, "nominees: &mut [Box<Nominee>],\n    stored: Option<resting::LiveOrder>,", "nominees: &mut [Box<Nominee>],\n    stored: Option<resting::LiveOrder>,\n    menu: Option<&ResearchMenu>,")
replace(module, "let selected = choose::<N>(c, intent, explicit, now, &trader, nominees, chunk)?;", """let selected = match menu {
        Some(menu) => research::select::<N>(a, c, intent, now, &trader, nominees, menu)?,
        None => choose::<N>(c, intent, explicit, now, &trader, nominees, chunk)?,
    };""")
replace(module, "if lots[i] != 0 {", "if lots[i] != 0 && menu.is_none() {")
replace(module, "    emit!(RouteExecuted {", """    if menu.is_some() {
        emit!(research::MenuCommitted { trader: c.record.financial, nonce: intent.nonce, lots, gross });
    }
    emit!(RouteExecuted {""")
# Let both policies use the release ordering, including the final quantity tie-break.
replace("crates/maker-interface/src/routing.rs", "    fn better(self,", "    pub fn better(self,")
print(OUT)
