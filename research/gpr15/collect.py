"""Extract signed observations from ignored directories. Re-run reconcile.py separately."""

from pathlib import Path
from collections import Counter, defaultdict
from base64 import b64decode
from hashlib import sha256
import sys
import json

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr14"))
from observe import ELF, VALIDATOR, KEYS, word, hx, balances, verify, group
from timing import trial
from route_check import collect as bridge, check

PROGRAM = "9f849115bd208508cf830a25ea09550292acee7682c3ba969898c741ed41fa0b"
LOCAL = Path(".local")
BATCHES = {
    "orders15": 1,
    "sweep15": 2,
    "roll15": 1,
    "rebound15": 1,
    "verifyteam": 1,
    "verifyserial": 1,
    "verifylive": 2,
    "p15quiet": 3,
    "p15active": 1,
    "p15window": 1,
    "normal15": 5,
    "busy15": 1,
    "quick15": 1,
    "price15": 2,
    "trade15": 1,
    "stair15": 1,
    "team15": 1,
    "shared15": 1,
    **{f"team{i}": 1 for i in (1, 2, 8)},
    **{f"width{i}": 1 for i in (0, 2, 4, 5, 10)},
}


def schedule(base, rows):
    by = defaultdict(list)
    for line in (base / "scheduler.trace").read_text().splitlines():
        us, kind, _, sig, worker = line.split()
        by[sig].append((int(us), kind, worker))
    ans = {}
    for label in ("background", "risk virtual", "risk physical"):
        workers = Counter()
        delays = []
        busy = []
        for t in rows:
            if t["label"] != label:
                continue
            events = sorted(by[t["sig"]])
            admitted = min(ts for ts, k, _ in events if k == "admitted")
            assigned, worker = min((ts, w) for ts, k, w in events if k == "assigned")
            started = min(ts for ts, k, _ in events if k == "worker")
            assert admitted <= assigned <= started
            workers[worker] += 1
            delays.append(started - admitted)
            busy.append((admitted, started))
        if not delays:
            continue
        delays.sort()
        ans[label] = dict(
            assigned=dict(sorted(workers.items())),
            p50_us=delays[(len(delays) - 1) // 2],
            p95_us=delays[(95 * len(delays) - 1) // 100],
            peak_us=delays[-1],
            span_us=max(b for a, b in busy) - min(a for a, b in busy),
        )
    return ans


def case(f, events):
    a = json.loads(f.read_text())
    name = f.parent.name
    tag = f.name.split("-native")[0]
    n = a["size"]
    cnt = (n + 39) // 40
    log = (f.parent / (tag + ".log")).read_text()
    assert log.splitlines()[-1].startswith("finalized")
    rows = a["records"]
    wire = (f.parent / (tag + "-messages.txt")).read_bytes()
    assert sorted(len(b64decode(x)) for x in wire.splitlines()) == sorted(
        t["bytes"] for t in rows
    )
    stages = []
    for e, (stage, snap, lite) in enumerate(
        zip(a["stages"], a["snapshots"], a["lite"], strict=True), 1
    ):
        r, z = map(b64decode, (stage, snap))
        m = 640 + 320 * ((e - 1) % 4)
        assert len(r) == len(z) == 32768
        assert [word(r, k) for k in (0, 48, 56, 64, 72, 144, 600, 608)] == [
            140013,
            cnt,
            cnt,
            2,
            e,
            0,
            n,
            e,
        ]
        assert r[m : m + 192] == z[m : m + 192] and word(z, m + 288) == cnt
        assert r[m + 192 : m + 296] == bytes(104) and word(r, m + 296) == e
        assert r[m : m + 48] == r[96:144] and r[m + 48 : m + 160] == r[288:400]
        assert word(r, 416, 16) == 0 and word(r, 432, 16) == word(r, 192, 16) + word(
            r, 320, 16
        )
        q = bytearray()
        for j in range(cnt):
            at = 1920 + 48 * j
            assert r[at + 32] == 2 and not r[at + 37]
            b = at + 40 + 2 * ((e - 1) % 4)
            for side in (0, 1):
                assert (
                    r[at + 35 + side] <= r[b + side] == z[b + side] <= r[at + 33 + side]
                )
                q.append(r[b + side])
        assert word(z, m + 304, 16) == word(r, 320, 16)
        (tx,) = [x for x in rows if x["label"] == f"seal {e}"]
        assert (
            lite["rollback"] == 14006
            and lite["cu"] == tx["cu"]
            and lite["hash"] == hx(r)
        )
        assert tx["slot"] <= word(r, 88)
        vals = {key: word(z, m + 16 * j, 16) for j, key in enumerate(KEYS)}
        vals["quota"] = hx(q)
        stages.append(
            dict(
                values=vals,
                seal=balances(r),
                after=balances(z),
                sig=tx["sig"],
                lite=lite,
            )
        )
    for e, images in enumerate([a["initial"], *a["projected"]]):
        assert len(images) == cnt
        h = sha256()
        for j, buf in enumerate(images):
            p = b64decode(buf)
            assert len(p) == 9600 and [word(p, k) for k in (0, 40, 48, 64, 72)] == [
                140014,
                j,
                min(40, n - 40 * j),
                e,
                0,
            ]
            h.update(p[256:9216] + bytes(384))
        assert h.hexdigest() == a["digests"][e]
    extra = a.get("extra", {})
    if a["mode"] == "route":
        extra.setdefault("unit", 1)
    return dict(
        run=name,
        n=n,
        x=a["out"],
        mode=a["mode"],
        wires=hx(wire),
        stages=stages,
        hashes=a["digests"],
        extra=extra,
        activity=a["activity"],
        timing=trial(f.parent, tag),
        schedule=schedule(f.parent, rows),
        **group(rows, events),
    )


def run(names):
    cases = []
    for name in names:
        base = LOCAL / name
        events = verify(base, ELF if name.startswith("p15") else PROGRAM)
        files = sorted(base.glob("*-native.json"))
        assert len(files) == BATCHES[name], name
        cases.extend(case(f, events) for f in files)
    ref = bridge(LOCAL / "p15route", LOCAL / "p15quiet")
    check(ref)
    return dict(
        program=PROGRAM, parent=ELF, validator=VALIDATOR, bridge=ref, cases=cases
    )


if __name__ == "__main__":
    source = run(sys.argv[1:] or BATCHES)
    cases = source.pop("cases")
    print(json.dumps(source)[:-1] + ',"cases":[')
    print(",\n".join(json.dumps(c, separators=(",", ":")) for c in cases))
    print("]}")
