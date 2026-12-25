"""Materialize a disposable, pinned checkout. Never patch the worktree or a running bank."""
import argparse
from pathlib import Path
import subprocess
import shutil

BASE = "64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def replace(file, old, new):
    text = file.read_text()
    assert text.count(old) == 1, (file, old)
    file.write_text(text.replace(old, new))


def prepare(tag, prototype):
    assert tag.isalnum()
    dest = ROOT / ".local" / ("r04-" + tag)
    dest.mkdir(parents=True)
    with subprocess.Popen(["git", "archive", BASE], cwd=ROOT, stdout=subprocess.PIPE) as archive:
        subprocess.run(["tar", "-x", "-C", dest], stdin=archive.stdout, check=True)
        assert archive.wait() == 0
    for sub in [Path("."), *Path("packages").glob("*"), *Path("tests").glob("*")]:
        nm = ROOT / sub / "node_modules"
        if nm.is_dir() and (dest / sub).is_dir():
            (dest / sub / "node_modules").symlink_to(nm)
    (dest / ".tools").symlink_to(ROOT / ".tools")
    tests = dest / "tests/rpc-contract"
    replace(tests / "v03-fills-rpc.ts", "  if (makerCapital) {", """
  if (process.env.R04_ARM) {
    const attach = await preparePortfolioInputs(await fixtureKey("timed-mark-reporter"));
    await attach(8);
    await (await import("./r04.js")).trial(settlementHarness());
    return;
  }
  if (makerCapital) {""")
    # Record actual writable account count at the same commitment as the CU result.
    replace(tests / "canonical-rpc-harness.ts", "loadedAccounts, feeLamports:",
            """loadedAccounts, writable: loadedAccounts - history.transaction.message.header.numReadonlySignedAccounts
          - history.transaction.message.header.numReadonlyUnsignedAccounts, feeLamports:""")
    shutil.copy(HERE / "bank.ts", tests / "r04.ts")
    if prototype:
        subprocess.run(["git", "apply", "--no-index", str(HERE / "candidate.patch")],
                       cwd=dest, check=True)
    (dest / ".arm").write_text("candidate" if prototype else "control")
    print(dest)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("tag")
    p.add_argument("--candidate", action="store_true")
    args = p.parse_args()
    prepare(args.tag, args.candidate)
