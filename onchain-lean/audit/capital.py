"""Compare the same signed capital instruction in two banks, Python and host Lean."""
import argparse
from collections import defaultdict
import csv
import difflib
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
EXPECTED = HERE / "capital.tsv"
sys.path.insert(0, str(ROOT / "tests/reference"))
from adjust_receipts import adjust
from capital_receipts import PRODUCERS, install, lane_exit, manage_lane, open_lane, publication, register_maker, retire


def replay(rust_dir, artifact, firm, replace, enroll, lane, producer, opening, control, adjustment, cases_file=None):
    checks = {"adjust_maker_capital": adjust, "manage_maker_lane": manage_lane, "open_maker_lane": open_lane, "register_maker": register_maker, "retire_maker": retire, "revoke_binding": publication, "reprice_binding": publication,
              "publish_binding": install, "enroll_binding": install,
              "retire_maker_lane": lane_exit, "release_flat_maker_capital": lane_exit}
    with (HERE / "handlers.tsv").open() as f:
        selectors = {r["selector"]: r["instruction"] for r in csv.DictReader(f, delimiter="\t")
                     if r["program"] == "clearing" and r["instruction"] in checks}
    if set(selectors.values()) != set(checks):
        raise ValueError("capital selectors missing")
    banks = []
    driver = ["node", "--import", "tsx", "tests/rpc-contract/lean-capital.ts", rust_dir]
    for program, flags in [(artifact, []), (firm, ["--firm"]),
                           (replace, ["--replace"]), (enroll, ["--enroll"]), (lane, ["--lane"]),
                           (producer, ["--producer"]), (opening, ["--opening"]),
                           (control, ["--control"]), (adjustment, ["--adjust"])]:
        result = subprocess.run([*driver, program, *flags], cwd=ROOT, text=True,
                                stdout=subprocess.PIPE, check=True)
        banks.extend(map(json.loads, result.stdout.splitlines()))
    # Give neither prediction the label, transaction result nor CU sample.
    fields = ("program", "accounts", "pdas", "ix", "time", "slot", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "MakerBank.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    groups = defaultdict(list)
    seen = set()
    for bank, args, row in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = bank["label"]
        selector = bytes(args["ix"][:8]).hex()
        if selector not in selectors or label in seen:
            raise ValueError(f"Wrong selector or repeated case {label}")
        seen.add(label)
        groups[selector].append(bank)
        predict = checks[selectors[selector]]
        events = []
        if predict in (open_lane, manage_lane):
            error, post, calls, events = predict(args)
        elif predict in (adjust, lane_exit):
            error, post, events = predict(args)
            calls = []
        elif predict in (install, register_maker):
            error, post, calls = predict(args)
        else:
            error, post = predict(args)
            calls = []
        if (error != bank["error"] or post != bank["post"] or calls != bank["calls"]
                or events != bank["events"]):
            raise ValueError(f"Independent receipt mismatch for {label}")
        expected = dict(accepted=error is None, post=[a["data"] for a in post], events=events,
                        owners=[a["program"] for a in post], funds=[int(a["lamports"]) for a in post])
        if predict in (adjust, lane_exit, open_lane, manage_lane):
            expected["committedEvents"] = events if error is None else []
        if selectors[selector] in ("enroll_binding", "register_maker", "open_maker_lane", "manage_maker_lane"):
            expected["calls"] = calls
        if json.loads(row) != expected:
            raise ValueError(f"Lean host mismatch for {label}")
    rows = ["instruction\tselector\tcommits\trefusals\tsecond_bank\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys"]
    for selector, name in sorted(selectors.items(), key=lambda pair: pair[1]):
        group = groups[selector]
        commits = sum(b["error"] is None for b in group)
        if not 0 < commits < len(group) or any(min(b["rust"], b["lean"]) <= 0 for b in group):
            raise ValueError(f"Incomplete capital comparison for {name}")
        if checks[name] is adjust:
            outcomes = {(b["error"] is None, len(b["events"])) for b in group}
            if outcomes != {(True, 3), (True, 4), (True, 5), (False, 0), (False, 1), (False, 2)}:
                raise ValueError("Missing adjustment commit or rollback event coverage")
            for direction in (0, 1):
                cases = [b for b in group if len(b["ix"]) >= 33 and b["ix"][16] == direction]
                if {b["error"] is None for b in cases} != {True, False}:
                    raise ValueError("Missing adjustment direction")
                signs = {int.from_bytes(b["accounts"][5]["data"][57:65], "little", signed=True)
                         for b in cases if b["error"] is None}
                if not {-1, 0, 1}.issubset(signs):
                    raise ValueError("Missing long, short or flat transfer")
            for b in group:
                if b["calls"] or (b["error"] is not None and b["post"] != b["accounts"]):
                    raise ValueError("Unexpected adjustment CPI or retained write")
        if checks[name] is lane_exit:
            outcomes = {(b["error"] is None, len(b["events"])) for b in group}
            if outcomes != {(True, 1), (True, 2), (True, 3), (False, 0), (False, 1)}:
                raise ValueError(f"Missing commit or rollback event coverage for {name}")
        if checks[name] is manage_lane:
            for key in PRODUCERS:
                cases = [b for b in group if len(b["accounts"]) >= 7
                         and bytes(b["accounts"][4]["address"]) == key]
                outcomes = {(b["error"] is None, len(b["calls"]), len(b["events"])) for b in cases}
                if outcomes != {(True, 1, 1), (False, 0, 0), (False, 1, 0), (False, 1, 1)}:
                    raise ValueError("Missing management commit, refusal or rollback after producer log")
                for b in cases:
                    if b["error"] is not None and b["post"] != b["accounts"]:
                        raise ValueError("Management refusal retained a write")
                    if b["calls"] and len(b["accounts"][5]["data"]) <= 8192:
                        raise ValueError("Missing full producer code on CPI")
                for code in (6010, 6014):
                    if not any(b["error"] == {"Custom": code} and b["events"] for b in cases):
                        raise ValueError("Missing counter or readback rollback after configuration")
        if checks[name] is open_lane:
            for key in PRODUCERS:
                cases = [b for b in group if len(b["accounts"]) >= 14
                         and bytes(b["accounts"][9]["address"]) == key]
                outcomes = {(b["error"] is None, len(b["calls"]), len(b["events"])) for b in cases}
                if outcomes != {(True, 2, 2), (False, 0, 0), (False, 1, 0),
                                (False, 2, 0), (False, 2, 2)}:
                    raise ValueError("Incomplete opening calls or attempted event coverage")
                for case in cases:
                    if case["error"] is not None and case["post"] != case["accounts"]:
                        raise ValueError("Lane opening retained a refused write")
                full = [b for b in cases if len(b["accounts"][10]["data"]) > 8192]
                if not (any(b["error"] is None for b in full) and
                        any(b["error"] == {"Custom": 6015} for b in full)):
                    raise ValueError("Missing opening checks against full ProgramData")
                for i in (4, 6):
                    if not any(not b["accounts"][i]["writable"] and not b["calls"] and
                               b["error"] == {"Custom": 2000} for b in cases):
                        raise ValueError(f"Missing early opening refusal for slot {i}")
        if checks[name] is register_maker:
            # Identify controls by the signed indices, independent of fixture labels.
            aliases = defaultdict(int)
            for case in group:
                keys = [bytes(a["address"]) for a in case["accounts"]]
                if len(keys) != 9 or len(set(keys)) == 9:
                    continue
                same = tuple((i, keys.index(k)) for i, k in enumerate(keys) if i != keys.index(k))
                if case["error"] is None or case["post"] != case["accounts"]:
                    raise ValueError("Repeated registration role committed a write")
                aliases[(same, len(case["calls"]))] += 1
            for dst, src, count in ((1, 0, 0), (3, 2, 0), (5, 4, 0), (6, 2, 2), (7, 6, 2), (8, 2, 0)):
                if aliases[(((dst, src),), count)] < len(PRODUCERS):
                    raise ValueError(f"Missing registration layout {dst} = {src}")
            for key in PRODUCERS:
                records = [b for b in group if len(b["accounts"]) >= 9
                           and bytes(b["accounts"][6]["address"]) == key]
                outcomes = {(b["error"] is None, len(b["calls"])) for b in records}
                if outcomes != {(False, 0), (False, 1), (False, 2), (True, 2)}:
                    raise ValueError("Missing first or second allocation coverage")
                full = [b for b in records if len(b["accounts"][7]["data"]) > 8192]
                if not (any(b["error"] is None for b in full) and
                        any(b["error"] == {"Custom": 6015} for b in full)):
                    raise ValueError("Missing full ProgramData comparisons")
        if checks[name] is publication:
            for family in (1, 2):
                outcomes = {b["error"] is None for b in group if len(b["accounts"]) >= 2
                            and b["accounts"][1]["data"][187:188] == [family]}
                if outcomes != {True, False}:
                    raise ValueError(f"Missing family {family} outcomes for {name}")
        if checks[name] is install:
            offset = 64 if name == "enroll_binding" else 72
            for family in (1, 2):
                outcomes = {(b["error"] is None, bool(b["calls"])) for b in group
                            if b["ix"][offset:offset+1] == [family]}
                required = {(False, False), (True, False)} if offset == 72 else {
                    (False, False), (True, True), (False, True)}
                if outcomes != required:
                    raise ValueError(f"Missing install family {family} outcomes for {name}")
        peaks = [max(b[k] for b in group) for k in ("lean", "rust", "size", "keys")]
        rows.append("\t".join(map(str, (name, selector, commits, len(group)-commits, len(group), *peaks))))
    if cases_file:
        with cases_file.open("w", newline="") as f:
            report = csv.writer(f, delimiter="\t", lineterminator="\n")
            report.writerow(("instruction", "case", "commit", "calls", "events",
                             "rust_cu", "lean_cu", "bytes", "keys"))
            for selector, group in groups.items():
                for b in group:
                    report.writerow((selectors[selector], b["label"], int(b["error"] is None),
                                     len(b["calls"]), len(b["events"]), b["rust"], b["lean"],
                                     b["size"], b["keys"]))
    return "\n".join(rows) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rust_dir", type=Path)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("firm", type=Path)
    parser.add_argument("replace", type=Path)
    parser.add_argument("enroll", type=Path)
    parser.add_argument("lane", type=Path)
    parser.add_argument("producer", type=Path)
    parser.add_argument("opening", type=Path)
    parser.add_argument("control", type=Path)
    parser.add_argument("adjustment", type=Path)
    parser.add_argument("--cases", type=Path, help="Write measured per-message resource counts")
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    actual = replay(args.rust_dir.resolve(), args.artifact.resolve(), args.firm.resolve(),
                    args.replace.resolve(), args.enroll.resolve(), args.lane.resolve(),
                    args.producer.resolve(), args.opening.resolve(), args.control.resolve(),
                    args.adjustment.resolve(), args.cases)
    if args.write:
        EXPECTED.write_text(actual)
    elif actual != EXPECTED.read_text():
        raise SystemExit("".join(difflib.unified_diff(EXPECTED.read_text().splitlines(True),
                                                       actual.splitlines(True))))
    print(actual, end="")
