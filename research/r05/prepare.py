"""Create a fresh, isolated-only demo market in an archived test checkout."""
import argparse
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
BASE = "64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"


def replace(file, old, new):
    text = file.read_text()
    assert text.count(old) == 1, (file, old)
    file.write_text(text.replace(old, new))


def prepare(tag, candidate):
    assert tag.isalnum()
    dest = ROOT / ".local" / ("r05-" + tag)
    dest.mkdir(parents=True)
    with subprocess.Popen(["git", "archive", BASE], cwd=ROOT, stdout=subprocess.PIPE) as arch:
        subprocess.run(["tar", "-x", "-C", dest], stdin=arch.stdout, check=True)
        assert arch.wait() == 0
    for group in (ROOT, *(ROOT/"packages").iterdir(), *(ROOT/"tests").iterdir()):
        d = dest / group.relative_to(ROOT)
        if d.is_dir() and (group/"node_modules").is_dir():
            (d/"node_modules").symlink_to(group/"node_modules")
    (dest/".tools").symlink_to(ROOT/".tools")
    (dest/".arm").write_text("candidate" if candidate else "control")
    tests = dest/"tests/rpc-contract"
    replace(tests/"v03-custody.ts", "crossEligible: 1,", "crossEligible: id === 8 ? 0 : 1,")
    # The baseline custody stress fixture attaches all markets to a cross wallet.
    # List 8 as isolated in both arms and explicitly verify this restriction.
    custody = tests/"v03-custody.ts"
    text = custody.read_text()
    start = text.index('  await h.send(\n    "fill remaining packed slots"')
    stop = text.index("  assert.equal((await raw(cross))", start)
    custody.write_text(text[:start]+"""  await reject("isolated-only market 8", [attach(extra[6])], [owner], 6006);
  await h.send("fill remaining packed slots",
    [attach(btc), ...extra.filter((_,i)=>i!==6).map(attach)], [owner]);
  const packed = await margin(cross);
  assert.deepEqual(packed.slots.map((s)=>s.market),
    Array.from({length:17},(_,i)=>i).filter(i=>i!==8));
"""+text[stop:])
    replace(tests/"v03-fills-rpc.ts", """        v.getAttachCrossMarketInstruction({
          owner,
          margin: cross,
          market: other,
        }),
      ],
      [owner],""", """      ],
      [],""")
    replace(tests/"v03-fills-rpc.ts", "  if (makerCapital) {", """
  if (process.env.R05_ARM) {
    const attach = await preparePortfolioInputs(await fixtureKey("timed-mark-reporter"));
    await attach(8);
    await (await import("./r05.js")).trial(settlementHarness());
    return;
  }
  if (makerCapital) {""")
    harness = tests/"canonical-rpc-harness.ts"
    replace(harness, "loadedAccounts, feeLamports:",
            """loadedAccounts, writable: loadedAccounts - history.transaction.message.header.numReadonlySignedAccounts
          - history.transaction.message.header.numReadonlyUnsignedAccounts, feeLamports:""")
    if not candidate:
        return
    # In the scratch ABI record creation writes a single layout count. No fill updates it.
    replace(harness, "async send(label, instructions, signers = [], expectedError) {", """
  async send(label, instructions, signers = [], expectedError) {
    instructions = instructions.map((ix:any) =>
      Buffer.from(ix.data ?? []).subarray(0,8).equals(Buffer.from([79,3,230,252,157,180,157,189]))
        ? {...ix,accounts:ix.accounts.map((a:any,i:number)=>i===1 ? {...a,role:1} : a)} : ix);
""")
    src = dest/"programs/clearing/src"
    replace(src/"ticks.rs", "pub cohort_base_cap: u64,",
            "pub cohort_base_cap: u64,\n    pub prepared: u64,")
    old = """pub struct PreparePositionRecord {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds="""
    replace(src/"ticks.rs", old, old.replace("account(seeds", "account(mut,seeds"))
    replace(src/"ticks.rs", "r.financial = *a.position.address();",
            "advance(&mut a.layout.prepared)?;\n    r.financial = *a.position.address();")
    replace(src/"execution/mod.rs", "pub(crate) mod adl;", "pub(crate) mod adl;\npub(crate) mod reopen;")
    replace(src/"lib.rs", "pub use execution::adl::*;", "pub use execution::adl::*;\npub use execution::reopen::*;")
    replace(src/"lib.rs", "        execution::collective::close(ctx,",
            "        require!(ctx.accounts.layout.market!=8, Fault::Profile);\n        execution::collective::close(ctx,")
    replace(src/"lib.rs", "    pub fn prepare_cross_record(", """
    pub fn reconcile_isolated(ctx: &mut Context<ReconcileIsolated>, epoch:u64, revision:u64) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::reopen::reconcile(ctx,epoch,revision)
    }
    pub fn prepare_cross_record(""")
    shutil.copy(ROOT/"research/r05/reopen.rs", src/"execution/reopen.rs")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    parser.add_argument("--candidate", action="store_true")
    opts = parser.parse_args()
    prepare(opts.tag, opts.candidate)
