"""Replay the pinned R05 control locally, or compare an existing completed run."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = "93752c691bc814a1066c1c320cd72971f553ab69"
CONTROL = "0ad8245f2f3a440bc12573560e830f7d26878056b7fb97b28df84f8ab3287d1a"
SCALE = 10**12  # schema seven


def archived(name):
    return subprocess.check_output(
        ["git", "show", f"{FIXTURE}:research/r05/{name}"], cwd=ROOT, text=True
    )


def run(elf, shadow=False, cash=False):
    if not shadow and hashlib.sha256(elf.read_bytes()).hexdigest() != CONTROL:
        raise ValueError("expected the R05 unified control binary")
    (ROOT / ".local").mkdir(exist_ok=True)
    lab = Path(tempfile.mkdtemp(prefix="recovery-", dir=ROOT / ".local"))
    print(f"Private scratch directory {lab}", flush=True)
    for name in ("docs", "ops", "node_modules", "packages", "tests", ".tools"):
        (lab / name).symlink_to(ROOT / name)
    fixture = lab / "research/r05"
    fixture.mkdir(parents=True)
    # git archive must run at the repository root, outside the scratch directory.
    script = archived("prepare.py").replace("cwd=ROOT,", "cwd=ROOT.parents[1],")
    (fixture / "prepare.py").write_text(script)
    subprocess.run(["python3", "-B", "research/r05/prepare.py", "baseline"], cwd=lab, check=True)
    control = lab / ".local/r05-baseline"
    shutil.copyfile(elf, control.with_suffix(".so"))
    shutil.copyfile(ROOT / "tests/rpc-contract/recovery-bank.ts",
                    control / "tests/rpc-contract/recovery-bank.ts")
    bank = 'import { recoveryBank } from "./recovery-bank.js";\n' + archived("bank.ts")
    for token, replacement in (
        ("const rows:object[]=[];", "const rows:object[]=[];\n  const snapshots = recoveryBank(c, id);"),
        ("rows.push({label,status,", "await snapshots.capture();\n    rows.push({label,status,"),
        ("await c.main.flush();", "await c.main.flush();\n  await snapshots.finalize();"),
    ):
        if bank.count(token) != 1:
            raise ValueError(token)
        bank = bank.replace(token, replacement)
    if shadow:
        tests = control / "tests/rpc-contract"
        shutil.copyfile(ROOT / "tests/rpc-contract/recovery-shadow.ts", tests / "recovery-shadow.ts")
        start = control / "ops/v03-native-pages.sh"
        start.write_text(start.read_text().replace("program_args=()", """
node --import tsx tests/rpc-contract/recovery-shadow.ts shadow-genesis
program_args=(--account-dir "$RIVALT_RUN_DIR/recovery-genesis")
"""))
        counterparty = tests / "v03-counterparty-rpc.ts"
        original = "const instructions = [buy, sell];"
        if counterparty.read_text().count(original) != 1:
            raise ValueError("relay fixture changed")
        counterparty.write_text('import { includeRegister } from "./recovery-shadow.js";\n'
            + counterparty.read_text().replace(original, """const instructions = [includeRegister(buy, buyer.shard, maker.shard),
      includeRegister(sell, seller.shard, maker.shard)];"""))
        bank = 'import { register, includeRegister } from "./recovery-shadow.js";\n' + bank
        bank = bank.replace("extra(pair,", "extra(includeRegister(pair),")
        bank = bank.replace('row.label.includes("relay ")', 'row.label.includes("relay ")||row.label.includes("rollback A/B")')
        relay = "  await f.relay(A,B,1000n,false,1n);"
        bank = bank.replace(relay, """
  const empty = await read(register);
  await f.relay(A,B,1000n,true,1n);
  assert.deepEqual(await read(register), empty);
""" + relay)
    if cash:
        bank = (ROOT / "tests/rpc-contract/recovery-cash.ts").read_text()
    (fixture / "bank.ts").write_text(bank)
    (fixture / "native.sh").write_text(archived("native.sh"))
    subprocess.run(["bash", "research/r05/native.sh", "baseline", "images"], cwd=lab,
                   env={**os.environ, "RIVALT_RECOVERY_CASH": str(int(cash))}, check=True)
    return control / ".local/images/fills"


def compare(path):
    control = json.loads((path / "r05.json").read_text())
    rows = control["rows"]
    cash = control["arm"] == "cash"
    if cash:
        buckets = control["buckets"]
        if len(buckets) != 4 or not all(0 <= v < 8 for v in buckets) or len(set(buckets)) < 2:
            raise ValueError("need multiple occupied shards")
        labels = ["flat debt", "collected on release", "rolled back", "partial", "withdrawn",
                  "second debt", "second collected", "second withdrawn"]
        revisions = [16, 17, 17, 18, 19, 27, 28, 29]
        refusals = [(t["label"], t["error"]) for t in control["tx"] if t["error"] is not None]
        if refusals != [
            ("cash empty pool", {"InstructionError": [0, {"Custom": 6035}]}),
            ("cash rollback", {"InstructionError": [1, {"Custom": 6012}]}),
        ]:
            raise ValueError("wrong refusal or rollback point")
        # Independent atom balances for the two losing trades, fees and wallet exits.
        balances = [
            (199, 199, 201, 0, 0), (189, 199, 201, 10, 0), (189, 199, 201, 10, 0),
            (189, 203, 201, 6, 0), (189, 199, 201, 0, 10), (189, 197, 199, 0, 10),
            (189, 197, 189, 10, 10), (189, 197, 189, 0, 20),
        ]
        for row, (a, b, c, pool, returned) in zip(rows, balances):
            if (list(map(int, row["cash"])) != [a, b, c, 1500]
                    or int(row["pool"]) != pool or int(row["returned"]) != returned
                    or a + b + c + pool + returned + int(row["pending"]) != 603):
                raise ValueError(("cash allocation", row["label"]))
    elif control["arm"] == "control":
        labels = ["gap", "pending", "pair closed", "capacity restored", "still held"]
        revisions = [5, 5, 7, 7, 7]
    else:
        raise ValueError("unknown trial")
    if [r["label"] for r in rows] != labels:
        raise ValueError("incomplete checkpoints")
    files = [path / f"observation-{i}.txt" for i in range(len(rows))]
    shadow = (path.parent / "recovery-genesis").is_dir()
    if cash and not shadow:
        raise ValueError("missing cash registers")
    extra = ["--shadow"] if shadow else []
    output = subprocess.check_output([
        "cargo", "run", "--locked", "--quiet", "-p", "rivalt-v03-clearing",
        "--features", "local-unified", "--example", "recovery_bank", "--", *extra, *files
    ], cwd=ROOT, text=True)
    observed = output.splitlines()
    if len(observed) != len(rows):
        raise ValueError("incomplete replay")
    for row, line, revision in zip(rows, observed, revisions):
        label, *fields = line.split()
        if label != "observed_only":
            raise ValueError(label)
        values = dict(item.split("=", 1) for item in fields)
        lots = list(map(int, row["lots"]))
        claims = list(map(int, row["claims"]))
        if len(claims) != len(lots) or sum(lots) or sum(claims) != int(row["pool"]):
            raise ValueError("control journal")
        flat = [amount for q, amount in zip(lots, claims) if not q]
        expected = dict(
            market=8, epoch=row["epoch"], policy=row["revision"], status=row["status"],
            members=len(lots), live=sum(q != 0 or c != 0 for q, c in zip(lots, claims)),
            open=sum(q != 0 for q in lots), encumbered=0,
            cross=0, fractional=0, receipts=0, dust_units=0,
            credit_units=sum(max(v, 0) for v in flat) * SCALE,
            debt_units=sum(max(-v, 0) for v in flat) * SCALE,
            pool_units=int(row["pool"]) * SCALE,
            compared="true" if int(row["epoch"]) else "false",
        )
        if shadow:
            expected["shadow_revision_sum"] = revision
        for key, amount in expected.items():
            if values[key] != str(amount):
                raise ValueError((row["label"], key, values[key], amount))
        print(row["label"], line)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--control-elf", type=Path)
    group.add_argument("--shadow", action="store_true", help="use the local shadow build")
    group.add_argument("--cash", action="store_true", help="two solvent cycles on eight shards")
    group.add_argument("--fills", type=Path)
    args = parser.parse_args()
    shadow = args.shadow or args.cash
    path = args.fills or run(ROOT / ".local/recovery-shadow.so" if shadow else args.control_elf, shadow, args.cash)
    compare(path)
