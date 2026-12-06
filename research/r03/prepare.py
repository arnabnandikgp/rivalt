"""Assemble an isolated R03 clearing crate on the checksummed R02.5 overlay."""
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
subprocess.run([sys.executable, "-B", "research/r02/phase5/prepare.py"], cwd=ROOT, check=True)
src = ROOT / ".local/r03/source"
shutil.copytree(ROOT / ".local/r025/source", src, dirs_exist_ok=True)
clearing = src / "programs/clearing/src"

def replace(name, old, new):
    path = clearing / name
    source = path.read_text()
    if source.count(old) != 1:
        raise ValueError(f"{name}: expected exactly one occurrence of {old}")
    path.write_text(source.replace(old, new))

shutil.copyfile(HERE / "accrual.rs", clearing / "execution/accrual.rs")
replace("execution/mod.rs", "mod accounts;", "mod accounts;\npub(crate) mod accrual;")
replace("execution/mod.rs", "c.fees\n        .accrue(&mut c.ledger, selected.fills.totals.fee_atoms)?;",
        "c.accrual.credit(c.record.financial, selected.fills.totals.fee_atoms)?;")
orders = (clearing / "orders.rs").read_text()
start = orders.index('    #[account(mut,seeds=[b"fee"')
end = orders.index('    #[account(mut,seeds=[b"margin"', start)
replace("orders.rs", orders[start:end], '''    #[account(mut,seeds=[b"r03_fee",market.address().as_ref(),&[accrual.shard]],bump=accrual.bump,has_one=market,constraint=accrual.version==VERSION && accrual.shard<ACCRUAL_SHARDS @ Fault::Version)]
    pub accrual: BorshAccount<LocalAccrual>,
''')
replace("lib.rs", "pub use execution::adl::*;", "pub use execution::accrual::*;\npub use execution::adl::*;")
replace("lib.rs", "    pub fn sweep_fees(ctx:", '''    pub fn research_open_accrual(ctx: &mut Context<OpenAccrual>, shard: u8) -> Result<()> {
        execution_only!(ctx);
        execution::accrual::open(ctx, shard)
    }
    pub fn sweep_fees(ctx:''')
replace("lib.rs", '''cfg!(feature = "local-settlement") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        capital::sweep(ctx)''', '''cfg!(feature = "local-settlement"), Fault::Profile
        );
        execution::accrual::fold(ctx)?;
        capital::sweep(ctx)''')
# Split component accounting from the release per-fill revisions. The atomic sweep
# owns the posted revisions. A count of historic fee transactions cannot block a spend.
method = "    pub(crate) fn accrue(&mut self, ledger: &mut CashLedger, amount: u64) -> Result<()> {"
replace("capital.rs",method,method+"""
        let fs_seq = self.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        let cl_seq = ledger.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        self.post_components(ledger, amount)?;
        self.sequence = fs_seq;
        ledger.sequence = cl_seq;
        Ok(())
    }

    pub(crate) fn post_components(&mut self, ledger: &mut CashLedger, amount: u64) -> Result<()> {""")
replace("capital.rs", """        let fs_seq = self.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        let cl_seq = ledger.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        self.insurance_atoms = next_ins;""", "        self.insurance_atoms = next_ins;")
replace("capital.rs", "        self.sequence = fs_seq;\n        ledger.active_atoms", "        ledger.active_atoms")
replace("capital.rs", "        ledger.fee_atoms = fees;\n        ledger.sequence = cl_seq;", "        ledger.fee_atoms = fees;")
print(src)
