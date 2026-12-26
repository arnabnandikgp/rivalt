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


def adl_scenario(shadow):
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
        bank = 'import { register, includeRegister } from "./recovery-shadow.js";\n' + bank
        bank = bank.replace("extra(pair,", "extra(includeRegister(pair),")
        bank = bank.replace('row.label.includes("relay ")', 'row.label.includes("relay ")||row.label.includes("rollback A/B")')
        relay = "  await f.relay(A,B,1000n,false,1n);"
        bank = bank.replace(relay, """
  const empty = await read(register);
  await f.relay(A,B,1000n,true,1n);
  assert.deepEqual(await read(register), empty);
""" + relay)
    return bank


def run(elf, shadow=False, cash=False, receipt=False, payments=False, insurance=False, resume=False):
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
    if shadow:
        tests = control / "tests/rpc-contract"
        shutil.copyfile(ROOT / "tests/rpc-contract/recovery-shadow.ts", tests / "recovery-shadow.ts")
        primary = tests / "v03-fills-rpc.ts"
        original = "v.getConfigureRiskLayoutInstruction({\n        ...init,"
        if primary.read_text().count(original) != 1:
            raise ValueError("primary layout fixture changed")
        primary.write_text('import { configure } from "./recovery-shadow.js";\n'
            + primary.read_text().replace(original, "await configure(0, {\n        ...init,"))
        counterparty = tests / "v03-counterparty-rpc.ts"
        body = counterparty.read_text()
        for old, new in (
            ("const instructions = [buy, sell];",
             """const instructions = [includeRegister(buy, buyer.shard, maker.shard),
      includeRegister(sell, seller.shard, maker.shard)];"""),
            ("v.getConfigureRiskLayoutInstruction({", "await configure(id, {"),
            ("cohortBaseCap: 4n * bookLots,\n      }),", """cohortBaseCap: 4n * bookLots,
      }, (ix, code) => send("incomplete layout " + code, [ix], [governance], code)),"""),
            ("  const levels = c.levels.map", "  await verifyInitialization(c);\n  const levels = c.levels.map"),
        ):
            if body.count(old) != 1:
                raise ValueError("fixture changed: " + old)
            body = body.replace(old, new)
        counterparty.write_text(
            'import { configure, includeRegister, verifyInitialization } from "./recovery-shadow.js";\n' + body)
    if payments or insurance:
        shutil.copyfile(ROOT / "packages/sdk/src/recovery.ts", control / "packages/sdk/src/recovery.ts")
        if payments:
            shutil.copytree(ROOT / "packages/sdk/src/generatedRecovery", control / "packages/sdk/src/generatedRecovery")
        name = "insurance" if insurance else "payments"
        bank = (ROOT / f"tests/rpc-contract/recovery-{name}.ts").read_text()
    elif cash:
        bank = (ROOT / "tests/rpc-contract/recovery-cash.ts").read_text()
    elif receipt:
        bank = (ROOT / "tests/rpc-contract/recovery-receipt.ts").read_text()
    else:
        bank = adl_scenario(shadow)
    (fixture / "bank.ts").write_text(bank)
    (fixture / "native.sh").write_text(archived("native.sh"))
    subprocess.run(["bash", "research/r05/native.sh", "baseline", "images"], cwd=lab,
                   env={**os.environ, "RIVALT_RESUME": str(int(resume)), "RIVALT_RECOVERY_CASH": str(int(cash or payments or insurance))}, check=True)
    return control / ".local/images/fills"


def receipt_expected(row):
    # Frozen obligations still occupy register rows. Only the receiver and
    # the short are economically open after the transfer.
    state = {
        # lots A/B/C/maker/receiver, remaining, finalized, draw, paid, cancelled, pool
        "rolled back": ([1, -4, 3, 0, 0], -1, False, 0, 0, 0, 0),
        "frozen": ([1, -4, 3, 0, 4], 2, False, 12, 0, 0, 64),
        "debtor": ([1, -4, 0, 0, 4], 1, False, 12, 0, 2, 64),
        "materialized": ([0, -4, 0, 0, 4], 0, False, 12, 1, 2, 64),
        "finalized": ([0, -4, 0, 0, 4], 0, True, 2, 1, 2, 76),
    }
    lots, remaining, finalized, draw, paid, cancelled, pool = state[row["label"]]
    if (list(map(int, row["lots"])) != lots or row["remaining"] != remaining
            or row["finalized"] != finalized
            or [int(row[k]) for k in ("draw", "paid", "writtenOff", "pool")]
            != [draw, paid, cancelled, pool]):
        raise ValueError(("receipt accounting", row["label"]))
    opened = sum(q != 0 for q in lots)
    receipts = int(remaining >= 0 and not finalized)
    return dict(market=8, epoch=0, policy=1, status=0, members=5 + int(remaining >= 0),
                live=opened + receipts, open=opened, encumbered=0, cross=0, fractional=0,
                receipts=receipts, dust_units=0, credit_units=0, debt_units=0,
                pool_units=pool * SCALE, compared="false")


def trading_expected(row, orders):
    lots = list(map(int, row["lots"]))
    claims = list(map(int, row["claims"]))
    if len(claims) != len(lots) or sum(lots) or sum(claims) != int(row["pool"]):
        raise ValueError("control journal")
    flat = [amount for q, amount in zip(lots, claims) if not q]
    encumbered = int(orders and row["orders"] > 0)
    return dict(
        market=8, epoch=row["epoch"], policy=row["revision"], status=row["status"],
        members=len(lots), live=encumbered + sum(q != 0 or c != 0 for q, c in zip(lots, claims)),
        open=sum(q != 0 for q in lots), encumbered=encumbered,
        cross=0, fractional=0, receipts=0, dust_units=0,
        credit_units=sum(max(v, 0) for v in flat) * SCALE,
        debt_units=sum(max(-v, 0) for v in flat) * SCALE,
        pool_units=int(row["pool"]) * SCALE,
        compared="true" if int(row["epoch"]) else "false",
    )


def compare(path):
    control = json.loads((path / "r05.json").read_text())
    rows = control["rows"]
    insurance = control["arm"] == "insurance"
    resume = control["arm"] == "resume"
    payments = resume or control["arm"] == "payments"
    receipt = control["arm"] == "receipt"
    orders = control["arm"] == "orders"
    cash = orders or control["arm"] == "cash"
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
        if orders:
            labels.extend(["reserve 0", "reserve 1", "cancel 0", "cancel 1"])
            revisions.extend([30, 30, 30, 31])
            balances.extend([balances[-1]] * 4)
            if [r["orders"] for r in rows] != [0] * 8 + [1, 2, 1, 0]:
                raise ValueError("incorrect order count")
            held = int(rows[8]["reserved"])
            if held <= 0 or any(int(r["reserved"]) != held * r["orders"] for r in rows):
                raise ValueError("incorrect reservation")
        for row, (a, b, c, pool, returned) in zip(rows, balances):
            if (list(map(int, row["cash"])) != [a, b, c, 1500]
                    or int(row["pool"]) != pool or int(row["returned"]) != returned
                    or a + b + c + pool + returned + int(row["pending"]) != 603):
                raise ValueError(("cash allocation", row["label"]))
    elif receipt:
        labels = ["rolled back", "frozen", "debtor", "materialized", "finalized"]
        revisions = [8, 10, 11, 12, 13]
        refusals = [(t["label"], t["error"]) for t in control["tx"] if t["error"] is not None]
        if refusals != [
            ("receipt insufficient insurance", {"InstructionError": [0, {"Custom": 6037}]}),
            ("receipt rollback", {"InstructionError": [1, {"Custom": 6023}]}),
            ("receipt premature", {"InstructionError": [0, {"Custom": 6012}]}),
        ]:
            raise ValueError("receipt refusal or rollback point")
    elif insurance:
        labels = ["gap", "recovery", "flat", "collected", "nineteen", "insured", "paid C", "paid A"]
        if control.get("reversed"):
            labels[-2:] = ["paid A", "paid C"]
        revisions = [11, 11, 14, 15, 15, 16, 17, 18]
        if ([int(r["pool"]) for r in rows] != [0, 0, 0, 80, 80, 100, 50, 0]
                or [int(r["ins"]) for r in rows] != [1, 1, 1, 1, 19, 0, 0, 0]
                or [r["status"] for r in rows] != [0] + [2] * 7):
            raise ValueError("incorrect insurance or pool allocation")
    elif payments:
        labels = ["gap", "pending", "pair closed", "rollback", "partial", "withdrawn"]
        revisions = [12, 12, 14, 14, 15, 16]
        if resume:
            labels += ["reopen rollback", "reopened", "new trade", "second pending", "second closed", "second paid"]
            revisions += [16, 16, 20, 20, 22, 23]
            if ([int(r["pool"]) for r in rows[6:]] != [0, 0, 0, 0, 110, 0]
                    or [int(r["returned"]) for r in rows[6:]] != [100] * 5 + [210]
                    or [int(r["epoch"]) for r in rows[6:]] != [1, 1, 1, 2, 2, 2]
                    or [int(r["revision"]) for r in rows[6:]] != [2, 3, 3, 4, 4, 4]
                    or [r["status"] for r in rows[6:]] != [1, 0, 0, 1, 1, 1]):
                raise ValueError("repeat incident")
        if ([int(r["pool"]) for r in rows[:6]] != [0, 0, 100, 100, 60, 0]
                or [int(r["returned"]) for r in rows[:6]] != [0, 0, 0, 0, 0, 100]
                or [r["status"] for r in rows[:6]] != [0, 1, 1, 1, 1, 1]):
            raise ValueError("incorrect release under hold")
        failure = {t["label"]: t["error"] for t in control["tx"]}
        for label, index, code in [
            ("R05 pending payment", 0, 6020), ("withhold incomplete proof", 0, 6027),
            ("revert second request", 1, 6012), ("refuse repeated payout", 0, 6012),
            ("risk stays paused", 0, 6020),
            *([("insufficient headroom", 0, 6013), ("insufficient lots", 0, 6011),
               ("stale second instruction", 1, 6034), ("prior epoch", 0, 6034),
               ("prior claim evidence", 0, 6020)] if resume else []),
        ]:
            if failure[label] != {"InstructionError": [index, {"Custom": code}]}:
                raise ValueError(label)
    elif control["arm"] == "control":
        labels = ["gap", "pending", "pair closed", "capacity restored", "still held"]
        revisions = [5, 5, 7, 7, 7]
    else:
        raise ValueError("unknown trial")
    if [r["label"] for r in rows] != labels:
        raise ValueError("incomplete checkpoints")
    if payments or insurance:
        subprocess.run(["node", "--import", "tsx", "packages/indexer/test/recovery-replay.ts", str(path.resolve())],
                       cwd=ROOT, check=True)
    files = [path / f"observation-{i}.txt" for i in range(len(rows))]
    shadow = (path.parent / "recovery-genesis").is_dir()
    initialized = path / "recovery-init.json"
    if initialized.is_file():
        setup = json.loads(initialized.read_text())
        if setup["primary"] != 32 or setup["shards"] != (8 if cash or payments or insurance else 1):
            raise ValueError("unexpected initial layouts")
        errors = [None, {"InstructionError": [0, {"Custom": 6027}]}]
        if cash or payments or insurance:
            errors.append({"InstructionError": [0, {"Custom": 6021}]})
        if [tx["error"] for tx in setup["tx"]] != errors + [None]:
            raise ValueError("initialization refusal or retry")
        shadow = True
    if (cash or receipt or payments or insurance) and not shadow:
        raise ValueError("missing registers")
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
        expected = receipt_expected(row) if receipt else trading_expected(row, orders)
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
    group.add_argument("--cash", action="store_true", help="two solvent cycles and packed orders on eight shards")
    group.add_argument("--receipt", action="store_true", help="two frozen members and an insurance refund")
    group.add_argument("--payments", action="store_true", help="signed private payout under a risk pause")
    group.add_argument("--insurance", action="store_true", help="two paid creditors after full insurance")
    group.add_argument("--resume", action="store_true", help="private governance reopening and second incident")
    group.add_argument("--fills", type=Path)
    args = parser.parse_args()
    args.payments |= args.resume
    shadow = args.shadow or args.cash or args.receipt or args.payments or args.insurance
    binary = ".local/recovery.so" if args.payments or args.insurance else ".local/recovery-shadow.so"
    path = args.fills or run(ROOT / binary if shadow else args.control_elf,
                             shadow, args.cash, args.receipt, args.payments, args.insurance, args.resume)
    compare(path)
