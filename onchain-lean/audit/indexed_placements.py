"""Paired direct replay, including the first order on an indexed isolated position."""
from base64 import b64decode
from collections import Counter
from hashlib import sha256
import argparse
import json
from pathlib import Path
import subprocess

from placements import HERE, ROOT, exposures, placement, price


def market_coverage(banks):
    def markets(bank):
        ma = b64decode(bank[7]["data"])
        count = int.from_bytes(ma[150:154], "little")
        return [int.from_bytes(ma[154+i*96:158+i*96], "little") for i in range(count)]

    coverage, widths = set(), set()
    refusals = {}
    for tx in banks:
        label = tx["label"]
        if tx["packed"] or int.from_bytes(b64decode(tx["ix"])[63:67], "little") != 19:
            raise ValueError("expected an individual order in market 19")
        if tx["error"]:
            refusals[label] = tx["error"]["Custom"]
            continue
        old, new = markets(tx["before"]), markets(tx["post"])
        if new != sorted(set(old) | {19}):
            raise ValueError((label, old, new))
        widths.add(len(new))
        if len(new) == 16:
            coverage.add((19 in old, new.index(19)))
    if widths != set(range(2, 17)) or coverage != {(was, i) for was in (True, False) for i in range(16)}:
        raise ValueError("missing portfolio sizes or insertion ordinals")
    expected = {"capacity": 6011, "capacity missing risk": 6027, "capacity stale": 6018,
                "missing risk": 6027, "missing state": 6027, "stale": 6018, "extra witness": 6028}
    expected.update(dict.fromkeys(("restricted sibling", "restricted claim", "restricted hold",
                                   "restricted order", "fee short", "sibling loss", "credit",
                                   "aggregate boundary"), 6012))
    if refusals != expected:
        raise ValueError(("changed portfolio refusals", refusals))


def entry_images(elf):
    images = [elf.with_name(f"place-{name}.so") for name in ("caller", "direct", "nested")]
    manifest = [f"{sha256(p.read_bytes()).hexdigest()}  {p.name}" for p in images]
    if images[1] != elf or manifest != (HERE / "place-depth.sha256").read_text().splitlines():
        raise ValueError("unexpected placement depth programs")
    return images[0], images[2]


def cases(rust, elf, output, portfolio, entry):
    if entry:
        program = "place"
        caller, nested = entry_images(elf)
    else:
        program = "portfolio" if portfolio else "indexed"
        digest = sha256(elf.read_bytes()).hexdigest()
        if (HERE / f"{program}.sha256").read_text().split() != [digest, f"{program}.so"]:
            raise ValueError(f"unexpected {program} comparison program")
    command = ["node", "--import", "tsx", "tests/rpc-contract/lean-placement.ts", rust, str(elf)]
    def run(*args, image=elf):
        result = subprocess.run([*command[:-1], str(image), *args], cwd=ROOT, stdout=subprocess.PIPE,
                                text=True, check=True)
        return [json.loads(line) for line in result.stdout.splitlines()]

    old = run()
    active = exposures(command)
    indexed = run("indexed")
    if (len(old), len(active), len(indexed)) != (228, 72, 156):
        raise ValueError("missing signed cases")
    details = ["profile\tinstruction\tcase\tround\tresult\tlean_cu\trust_cu\tbytes\tkeys"]
    stats = ["profile\tinstruction\tcommits\trefusals\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys"]
    expected, offsets = {}, set()
    errors = Counter()
    groups = [("flat", old), ("active", active), ("indexed", indexed)]
    if portfolio or entry:
        cross = run("portfolio")
        if len(cross) != 64 or len({t["label"] for t in cross}) != 64:
            raise ValueError("incomplete portfolio fixtures")
        market_coverage(cross)
        groups.append(("portfolio", cross))
    if entry:
        groups.append(("access", run("access")))
        groups.append(("nested", run("nested", str(caller), image=nested)))
    for label, banks in groups:
        for packed in (False, True):
            name = "place_packed_order" if packed else "place_resting_order"
            group = [tx for tx in banks if tx["packed"] == packed]
            if (label == "indexed" and not packed) or (label == "portfolio" and packed):
                if group:
                    raise ValueError(f"incorrect order type for {label}")
                continue
            if label in ("access", "nested"):
                required = {"authorized", "other mode", "other mode session",
                            "other mode revision", "other mode short row"}
                if label == "access":
                    required.add("other mode extra")
                if Counter(t["label"] for t in group) != Counter(required):
                    raise ValueError("missing margin mode or depth controls")
            commits = 0
            for tx in group:
                reference, _, entry = placement(tx["before"], tx["ix"], tx["slot"],
                                                 tx["time"], tx["legacy"], tx["height"])
                for field, value in reference.items():
                    if value != tx[field]:
                        raise ValueError((name, tx["label"], tx["round"], field))
                code = reference["error"]["Custom"] if reference["error"] else 0
                if code == 6099 or not 0 < tx["leanCu"] <= 1400000:
                    raise ValueError((name, tx["label"], code))
                if tx["height"] != (2 if label == "nested" else 1):
                    raise ValueError("wrong placement depth")
                if label in ("access", "nested"):
                    direct = 0 if tx["label"] == "authorized" else 6006
                    if code != (6025 if label == "nested" else direct):
                        raise ValueError((name, label, tx["label"], code))
                commits += int(not code)
                details.append("\t".join(map(str, [label, name, tx["label"], tx["round"], code,
                                                  tx["leanCu"], tx["cu"], tx["wire"], tx["keys"]])))
                if label != "indexed":
                    continue
                record = b64decode(tx["before"][8]["data"])
                if record[81] != 1:
                    raise ValueError("expected indexed position")
                if not code:
                    offsets.add((record[82], record[91]))
                else:
                    errors[code, len(reference["events"])] += 1
                if code not in (6022, 6023):
                    # No sibling holds on an indexed position.
                    expected[id(tx)] = f"{entry[3]} {entry[4]}" if entry else "refuse"
            maxima = [max(b[k] for b in group) for k in ("leanCu", "cu", "wire", "keys")]
            stats.append("\t".join(map(str, [label, name, commits, len(group)-commits, *maxima])))
    if offsets != {(side, i) for side in (0, 1) for i in range(64)}:
        raise ValueError("missing successful tick departure")
    if errors != {(6022, 0): 4, (6023, 0): 4, (6010, 0): 2, (6012, 0): 4,
                  (6028, 1): 2, (6010, 1): 2}:
        raise ValueError(f"changed refusal or retained logs {errors}")
    quotes = price(indexed, {id(tx): "remaining 0" if id(tx) in expected else "refuse"
                             for tx in indexed}, True)
    if quotes != expected:
        raise ValueError("indexed host quote differs")
    print("Indexed placement replay, 128 side and offset pairs", dict(errors))
    print("\n".join(stats))
    if stats != (HERE / f"{program}-cases.tsv").read_text().splitlines():
        raise ValueError(f"{program} resources changed")
    if output:
        output.write_text("\n".join(details)+"\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("elf", type=Path)
    parser.add_argument("--cases", type=Path)
    profile = parser.add_mutually_exclusive_group()
    profile.add_argument("--portfolio", action="store_true")
    profile.add_argument("--entry", action="store_true")
    args = parser.parse_args()
    cases(args.rust, args.elf, args.cases, args.portfolio, args.entry)
