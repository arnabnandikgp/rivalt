"""Compare single-market signed Rust with a reference, Lean host and direct LiteSVM replay."""
import argparse
from hashlib import sha256
from base64 import b64decode, b64encode
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

from cross_request import check_cross
from packed_selection import check_selection
from page_placement import check_pages
from placement_position import check_positions

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from flat_placements import placement, snapshot_error


def price(banks, balances, active):
    inputs, targets = [], []
    for tx in banks:
        prior = balances[id(tx)]
        if prior == "refuse":
            continue
        bank = tx["before"]
        risk = b64decode(bank[5]["data"])
        margin = b64decode(bank[7]["data"])
        if tx["packed"]:
            address = b64decode(bank[8]["data"])[10:42]
            margin = next(b64decode(a["data"]) for a in bank[10:] if b64decode(a["key"]) == address)
        elif int.from_bytes(margin[150:154], "little") > 1:
            raise ValueError("expected single market")
        data = risk+margin+b64decode(tx["ix"])
        inputs.append(" ".join(map(str, [int(tx["packed"]), prior.split()[1], *data])))
        targets.append(id(tx))
    result = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             HERE / ("ActiveQuote.lean" if active else "FlatQuote.lean")],
                            input="\n".join(inputs)+"\n",
                            cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stdout[-500:]+result.stderr[-500:])
    quotes = dict(zip(targets, result.stdout.splitlines(), strict=True))
    print(len(quotes), "Lean quotes after reader checks,",
          sum(x == "refuse" for x in quotes.values()), "financial refusals")
    return quotes


def check_postings(banks, balances, masks, quotes):
    cases = []
    for tx in banks:
        quote = quotes.get(id(tx), "refuse")
        if quote == "refuse":
            continue
        packed, pre = tx["packed"], tx["before"]
        indices = [7, 8]
        if packed:
            address = b64decode(pre[8]["data"])[10:42]
            matches = [i for i in range(10, len(pre)) if b64decode(pre[i]["key"]) == address]
            if len(matches) != 1:
                raise ValueError("expected unique isolated position")
            indices.extend(matches)
        indices.append(9)
        keys = b64decode(pre[0]["key"])+b64decode(pre[7]["key"])
        msg = b64decode(tx["ix"])
        before = keys+b"".join(b64decode(pre[i]["data"]) for i in indices)+msg
        after = keys+b"".join(b64decode(tx["post"][i]["data"]) for i in indices)+msg
        for i, (a, b) in enumerate(zip(pre, tx["post"], strict=True)):
            if (dict(a, data=b["data"]) if i in indices else a) != b:
                raise ValueError(f"unexpected metadata or account change at {i}")
        params = [int(packed), len(pre)-10, masks[id(tx)] if packed else 0,
                  balances[id(tx)].split()[1], *quote.split()]
        cases.append(((packed, tx["label"], tx["round"]), " ".join(map(str, [*params, *before])),
                      str(tx["error"]["Custom"] if tx["error"] else 0), b64encode(after).decode(),
                      "|".join("Program data: " + event for event in tx["events"])))
    actual = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             HERE / "FlatCommit.lean"], input="".join(c[1]+"\n" for c in cases),
                            cwd=ROOT, text=True, capture_output=True)
    if actual.returncode:
        raise ValueError(actual.stdout[-200:]+actual.stderr[-500:])
    lines = iter(actual.stdout.splitlines())
    for context, _, code, bank, logs in cases:
        observed, image, events = next(lines), next(lines), next(lines)
        if observed != code:
            raise ValueError(f"{context} Lean posting returned {observed}, Rust {code}")
        if image != bank:
            changes = [i for i, (a, b) in enumerate(zip(b64decode(image), b64decode(bank), strict=True))
                       if a != b]
            raise ValueError(f"{context} posting bytes differ at {changes[:10]}")
        if events != logs:
            raise ValueError(f"{context} posting events differ")
    if next(lines, None) is not None:
        raise ValueError("unexpected trailing posting result")
    print(len(cases), "Lean postings with bank and logs,",
          sum(c[2] != "0" for c in cases), "rolled back")


def check_histories(banks):
    """Reconcile active rows with the aggregate after every committed step."""
    selected = {(packed, label): count for packed in (False, True)
                for label, count in (("siblings", 3), ("siblings short", 2))}
    selected[True, "full pages"] = 33
    for status in (2, 3, 4):
        selected[True, f"reuse {status}"] = 1
    for (packed, label), length in selected.items():
        history = [tx for tx in banks if tx["packed"] == packed and tx["label"] == label]
        if [tx["round"] for tx in history] != list(range(length)):
            raise ValueError(f"missing {packed} {label} history")
        prior, live = {}, {}
        for tx in history:
            before = tx["before"]
            for a in before:
                if a["key"] in prior and prior[a["key"]] != a["data"]:
                    raise ValueError(f"{label} changed between steps")
            post = tx["post"]
            prior.update({a["key"]: a["data"] for a in post})
            msg = b64decode(tx["ix"])
            data = b64decode(post[9]["data"])
            if packed:
                ident = int.from_bytes(msg[-8:], "little")
                start = 109+390*(ident % 16)
                row = data[start:start+390]
                addr = b64decode(post[8]["data"])[10:42]
                position = next(b64decode(a["data"]) for a in post[10:] if b64decode(a["key"]) == addr)
                actual = position[137:149]
            else:
                ident = int.from_bytes(data[42:50], "little")
                row = data
                ma = b64decode(post[7]["data"])
                actual = ma[238:250]
                if ma[91:99] != actual[:8]:
                    raise ValueError("cross aggregate differs from its only market")
            if not tx["error"]:
                end = 201+44*int.from_bytes(row[197:201], "little")
                if row[end+56] != 1 or int.from_bytes(row[42:50], "little") != ident:
                    raise ValueError("expected active order")
                live[ident] = sum(int.from_bytes(row[i:i+8], "little") for i in (end+40, end+48))
            if packed:
                mask = sum(1 << (i % 16) for i in live if i % 64 // 16 == data[106])
                if mask != int.from_bytes(data[107:109], "little"):
                    raise ValueError("active rows do not match the mask")
            if actual != sum(live.values()).to_bytes(8, "little")+len(live).to_bytes(4, "little"):
                raise ValueError(f"{label} count or hold differs from the active rows")
        if label == "full pages" and (len(live), sum(live.values())) != (32, 362):
            raise ValueError("expected 32 orders holding 362 after the replacement")
    print(len(selected), "signed histories reconciled through both pages")


def exposures(command):
    """Verify every seed, then allow only the declared synthetic state change."""
    seed, tests = {}, []
    result = subprocess.run([*command, "active"], cwd=ROOT, stdout=subprocess.PIPE,
                            text=True, check=True)
    for line in result.stdout.splitlines():
        tx = json.loads(line)
        key = tx["packed"], tx["label"]
        if not tx["round"]:
            prediction, _, _ = placement(tx["before"], tx["ix"], tx["slot"], tx["time"], tx["legacy"])
            if key in seed or tx["error"] or any(tx[k] != v for k, v in prediction.items()):
                raise ValueError(f"{key} initial order")
            seed[key] = tx
            continue
        if tx["round"] != 1:
            raise ValueError(f"{key} unexpected round")
        original = seed.pop(key)["post"]
        prior = {a["key"]: a for a in original}
        bank = tx["before"]
        target = b64decode(bank[8]["data"])[10:42]
        found = False
        for i, a in enumerate(bank):
            if a["key"] not in prior:
                if i not in (9, 10, 11):
                    raise ValueError(f"{key} unexpected new account {i}")
                continue
            old = prior[a["key"]]
            expected = bytearray(b64decode(old["data"]))
            actual = b64decode(a["data"])
            if b64decode(a["key"]) == target:
                start = 57 if tx["packed"] else 158
                if not int.from_bytes(actual[start:start+8], "little", signed=True):
                    raise ValueError(f"{key} expected nonflat leg")
                expected[start:start+72] = actual[start:start+72]
                found = True
            if i == 5:
                for start, width in ((181, 16), (213, 1), (222, 8)):
                    expected[start:start+width] = actual[start:start+width]
            if dict(old, data=b64encode(expected).decode()) != a:
                raise ValueError(f"{key} unexpected change between steps at account {i}")
        if not found:
            raise ValueError(f"{key} missing position")
        tests.append(tx)
    if seed or len({(t["packed"], t["label"]) for t in tests}) != 72 or len(tests) != 72:
        raise ValueError("incomplete exposure coverage")
    return tests


def paired(banks, cases, profile):
    names = {False: "place_resting_order", True: "place_packed_order"}
    peaks = ["instruction\tcommits\trefusals\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys"]
    detail = ["instruction\tcase\tround\tresult\tlean_cu\trust_cu\tbytes\tkeys"]
    for packed, name in names.items():
        subset = [b for b in banks if b["packed"] == packed]
        commits = sum(b["error"] is None for b in subset)
        for b in subset:
            err = b["error"]["Custom"] if b["error"] else 0
            if err == 6099 or not 0 < b["leanCu"] <= 1400000:
                raise ValueError(f"outside {profile} comparison {name} {b['label']}")
            detail.append("\t".join(map(str, [name, b["label"], b["round"], err, b["leanCu"],
                                              b["cu"], b["wire"], b["keys"]])))
        maxima = [max(b[key] for b in subset) for key in ("leanCu", "cu", "wire", "keys")]
        peaks.append("\t".join(map(str, [name, commits, len(subset)-commits, *maxima])))
    if peaks != (HERE / f"{profile}-cases.tsv").read_text().splitlines():
        raise ValueError(f"changed {profile} comparison {peaks}")
    if cases:
        cases.write_text("\n".join(detail)+"\n")
    print("Paired direct LiteSVM subset", profile)
    print("\n".join(peaks))


def main(rust, elf, cases, active):
    command = ["node", "--import", "tsx", "tests/rpc-contract/lean-placement.ts", rust]
    if elf:
        digest = sha256(elf.read_bytes()).hexdigest()
        name = "active-direct" if active else "flat-direct"
        if (HERE / f"{name}.sha256").read_text().split() != [digest, f"{name}.so"]:
            raise ValueError(f"unexpected {name} comparison program")
        command.append(str(elf))
    result = subprocess.run(command,
                            cwd=ROOT, stdout=subprocess.PIPE, text=True, check=True)
    counts = Counter()
    records, resources, exits = [], [], []
    locations = set()
    banks = [json.loads(line) for line in result.stdout.splitlines()]
    if elf:
        paired(banks, cases, "active-flat" if active else "flat")
    if active:
        tests = exposures(command)
        paired(tests, cases.with_name(cases.stem+"-exposures.tsv") if cases else None, "active")
        banks.extend(tests)
    check_histories(banks)
    check_selection([tx for tx in banks if tx["packed"]])
    check_positions(banks, snapshot_error)
    balances, masks = check_pages([tx for tx in banks if tx["packed"]], snapshot_error)
    balances.update(check_cross([tx for tx in banks if not tx["packed"]], snapshot_error))
    quotes = price(banks, balances, active)
    check_postings(banks, balances, masks, quotes)
    for tx in banks:
        context = tx["packed"], tx["label"], tx["round"]
        prediction, record, entry = placement(tx["before"], tx["ix"], tx["slot"], tx["time"], tx["legacy"])
        for k, v in prediction.items():
            if tx[k] != v:
                if k == "post":
                    changed = [i for i, (a, b) in enumerate(zip(tx[k], v, strict=True)) if a != b]
                    raise ValueError(f"{context} post accounts {changed}")
                raise ValueError(f"{context} {k}: Rust {tx[k]}, predicted {v}")
        counts["packed" if tx["packed"] else "individual", "refuse" if tx["error"] else "commit"] += 1
        quote = quotes.get(id(tx), "refuse")
        if entry:
            packed, complete, original, risk, total = entry
            if quote != f"{risk} {total}":
                raise ValueError(f"{context} Lean quote {quote}, reference {risk} {total}")
            after = bytearray(original)
            after[101:109] = b64decode(tx["post"][7]["data"])[101:109]
            after[217:] = b64decode(tx["post"][8]["data"])[108:124]
            attempted = tx["events"][:-1] if record else tx["events"]
            used = masks[id(tx)] if packed else 0
            count = len(tx["before"])-10
            if (used == 2**count-1) != complete:
                raise ValueError(f"{context} unexpected used-account mask {used}")
            exits.append((" ".join(map(str, [int(packed), count, used, *original])),
                          str(tx["error"]["Custom"] if tx["error"] else 0),
                          b64encode(after).decode(),
                          "|".join("Program data: " + event for event in attempted)))
        elif quote != "refuse":
            raise ValueError(f"{context} unexpected Lean quote {quote}")
        if record:
            args, data, image, event = record
            records.append((" ".join(map(str, [*args, *quote.split(), *data])), image, event))
            if tx["label"].startswith("location "):
                locations.add(int(tx["label"].split()[1]))
        resources.append((tx["wire"], tx["keys"], tx["cu"]))
    if locations != set(range(32)) or len(counts) != 4:
        raise ValueError("missing placement outcomes")
    lean = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                           HERE / "PlacedRecords.lean"], input="".join(r[0]+"\n" for r in records),
                          text=True, capture_output=True, cwd=ROOT)
    if lean.returncode:
        raise ValueError(lean.stdout[-500:] + lean.stderr[-500:])
    expected = [part for r in records for part in r[1:]]
    if lean.stdout.splitlines() != expected:
        raise ValueError("Lean order, sibling bytes or event diverged")
    actual = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             HERE / "PlacementExit.lean"], input="".join(r[0]+"\n" for r in exits),
                            text=True, capture_output=True, cwd=ROOT)
    if actual.returncode:
        raise ValueError(actual.stdout[-500:] + actual.stderr[-500:])
    if actual.stdout.splitlines() != [part for r in exits for part in r[1:]]:
        raise ValueError("Lean completion counters or membership logs diverged")
    print(len(exits), "Lean exit controls", sum(x[1] != "0" for x in exits), "late refusals",
          sum(x[1] != "0" and bool(x[3]) for x in exits), "with retained logs")
    print(len(resources), "signed single-market placements on local unified Rust", dict(counts))
    print("maxima bytes, keys, CU", *(max(v) for v in zip(*resources)))
    print(len(records), "Lean writer checks using Lean quote amounts")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("elf", nargs="?", type=Path)
    parser.add_argument("--cases", type=Path)
    parser.add_argument("--active", action="store_true")
    args = parser.parse_args()
    if args.active and not args.elf:
        parser.error("--active requires a comparison ELF")
    if args.cases and not args.elf:
        parser.error("--cases requires a comparison ELF")
    main(args.rust, args.elf, args.cases, args.active)
