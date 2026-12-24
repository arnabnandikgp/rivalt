"""Reduce ignored native runs to replayable compact observations without secret or wire data."""

from base64 import b64decode
from collections import Counter, defaultdict
import json
from hashlib import sha256
from pathlib import Path
import sys
from reference import SUMS, BALANCES

VALIDATOR = "58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e"
ELF = "c0493d2c484a5b303b9c1d165ee4d05b6bfe6770ee41fe688c4132994f04b8ce"


def hx(data):
    return sha256(data).hexdigest()


def extract(path, schedule):
    a = json.loads(path.read_text())
    size = a["size"]
    pages = (size + 39) // 40
    active = a.get("activity", [])
    records = a["records"]
    assert len({t["sig"] for t in records}) == len(records)
    wire = path.with_name(
        path.name.replace("-native.json", "-messages.txt")
    ).read_bytes()
    assert len(wire.splitlines()) == len(records)
    assert sorted(len(b64decode(t)) for t in wire.splitlines()) == sorted(
        t["bytes"] for t in records
    )
    matched = Counter()
    groups = defaultdict(list)
    failures = Counter()
    for row in records:
        events = schedule[row["sig"]]
        assert {"admitted", "assigned", "worker"} <= events.keys(), (path, row, events)
        matched.update(events)
        label = row["label"]
        if row["err"]:
            failures[label, row["err"]] += 1
            category = "refused"
        elif label in [
            "init",
            "register",
            "snapshot",
            "first scan",
            "restart",
            "review while reserved",
            "speculative",
            "coalesced recheck",
            "competing",
            "race repair",
            "clear active",
            "late repair",
            "late plan",
        ]:
            category = label
        elif label.split()[0] in ["plan", "seal", "project", "scan"]:
            category = label
        elif label == "ordinary review":
            category = label
        else:
            category = "writes"
        groups[category].append(row)

    def group(tx):
        return [
            len(tx),
            sum(t["cu"] for t in tx),
            max(t["cu"] for t in tx),
            max(t["bytes"] for t in tx),
            max(t["keys"] for t in tx),
            len({t["slot"] for t in tx}),
        ]

    summaries = []
    for idx, b in enumerate(a["stages"]):
        r = b64decode(b)

        def small(off):
            return int.from_bytes(r[off : off + 8], "little")

        assert len(r) == 9600 and small(0) == 130013
        assert [small(i) for i in (48, 56, 64, 72, 144, 152, 160, 168, 600)] == [
            pages,
            pages,
            2,
            idx + 1,
            0,
            pages,
            0,
            len(a["trace"]) + (2 * pages if active else 0),
            size,
        ]
        assert len({r[640 + 35 * i : 672 + 35 * i] for i in range(pages)}) == pages
        assert all(r[672 + 35 * i] == 3 for i in range(pages))
        t = groups[f"seal {idx + 1}"][0]
        assert small(88) >= t["slot"]
        assert a["lite"][idx] == dict(cu=t["cu"], rollback=13006, hash=hx(r))
        fields = {
            k: int.from_bytes(r[176 + 16 * j : 192 + 16 * j], "little", signed=True)
            for j, k in enumerate(BALANCES + SUMS)
        }
        summaries.append(
            dict(
                values=fields,
                revision=small(80),
                signature=t["sig"],
                slot=t["slot"],
                confirmed_ms=t["ms"],
                lite=a["lite"][idx],
            )
        )
    for idx, encoded in enumerate([a["initial"], *a["projected"]]):
        data = [b64decode(v) for v in encoded]
        assert len(data) == pages
        for j, p in enumerate(data):
            assert len(p) == 9600 and int.from_bytes(p[:8], "little") == 130014
            assert int.from_bytes(p[40:48], "little") == j and int.from_bytes(
                p[48:56], "little"
            ) == min(40, size - 40 * j)
            assert p[8:40] == data[0][8:40]
        assert hx(b"".join(p[256:] for p in data)) == a["digests"][idx]
    return dict(
        n=size,
        varied=a["out"],
        activity=active,
        tx=len(records),
        events=dict(matched),
        message_hash=hx(wire),
        groups={name: group(tx) for name, tx in sorted(groups.items())},
        refusals={name: [code, n] for (name, code), n in sorted(failures.items())},
        rent=int(a["rent"]),
        trace=a["trace"],
        discovered=a["discovered"],
        digests=a["digests"],
        stages=summaries,
    )


def hold(path, schedule):
    a = json.loads(path.read_text())
    for t in a["records"]:
        assert {"admitted", "assigned", "worker"} <= schedule[t["sig"]].keys()
    assert len(a["records"]) == len({t["sig"] for t in a["records"]}) == 18
    return a


def run(paths):
    cases = []
    controls = []
    for base in paths:
        assert [
            line.split()[0] for line in (base / "pins").read_text().splitlines()
        ] == [VALIDATOR, ELF]
        assert hx((base / "loaded.so").read_bytes()) == ELF
        schedule = defaultdict(Counter)
        for line in (base / "scheduler.trace").read_text().splitlines():
            _, event, _, sig, _ = line.split()
            schedule[sig][event] += 1
        for file in sorted(base.glob("*-native.json")):
            cases.append(extract(file, schedule))
        for file in sorted(base.glob("*-holds.json")):
            controls.append(hold(file, schedule))
    cases.sort(key=lambda x: (bool(x["activity"]), x["n"], x["varied"]))
    # One line per trial keeps the entire artifact small.
    print('{"elf":"' + ELF + '","validator":"' + VALIDATOR + '","cases":[')
    print(",\n".join(json.dumps(item, separators=(",", ":")) for item in cases))
    assert len(controls) == 1
    print('],"controls":' + json.dumps(controls[0], indent=2) + "}")


if __name__ == "__main__":
    run([Path(p) for p in sys.argv[1:]])
