"""Read local native observations and retain only compact facts in version control."""

from pathlib import Path
from hashlib import sha256
from base64 import b64decode
from collections import Counter, defaultdict
import json
import sys

ELF = "6c2b7f9332635d5f977660d611ea15de04624ec4fb4d6e17fe1636c00b4c2146"
VALIDATOR = "58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e"
KEYS = "price index peer gross gap collected need_long need_short eligible_long eligible_short budget draw awards new_lock used_long used_short carry dust".split()


def hx(b):
    return sha256(b).hexdigest()


def word(buf, pos, n=8):
    return int.from_bytes(buf[pos : pos + n], "little", signed=n == 16)


def balances(r):
    return [word(r, j, 16) for j in [176, 192, 208, 224, 240, 256, 272, 576]]


def verify(path, elf=ELF):
    assert [line.split()[0] for line in (path / "pins").read_text().splitlines()] == [
        VALIDATOR,
        elf,
    ]
    assert hx((path / "loaded.so").read_bytes()) == elf
    events = defaultdict(Counter)
    for line in (path / "scheduler.trace").read_text().splitlines():
        _, event, _, sig, _ = line.split()
        events[sig][event] += 1
    return events


def group(rows, events):
    assert len(set(r["sig"] for r in rows)) == len(rows)
    groups = defaultdict(list)
    failures = Counter()
    matched = Counter()
    for r in rows:
        observed = events[r["sig"]]
        assert {"admitted", "assigned", "worker"} <= observed.keys()
        matched.update(observed)
        if r["err"]:
            failures[r["label"], r["err"]] += 1
        groups["refused" if r["err"] else r["label"]].append(r)

    def metric(ts):
        return [
            len(ts),
            sum(t["cu"] for t in ts),
            max(t["cu"] for t in ts),
            max(t["bytes"] for t in ts),
            max(t["keys"] for t in ts),
            len({t["slot"] for t in ts}),
        ]

    return dict(
        tx=len(rows),
        events=dict(matched),
        groups={name: metric(ts) for name, ts in sorted(groups.items())},
        refused={
            name: [code, count] for (name, code), count in sorted(failures.items())
        },
    )


def extract(file, events):
    a = json.loads(file.read_text())
    mode = a["mode"]
    n = a["size"]
    count = (n + 39) // 40
    rows = a["records"]
    wire = file.with_name(
        file.name.replace("-native.json", "-messages.txt")
    ).read_bytes()
    assert sorted(len(b64decode(v)) for v in wire.splitlines()) == sorted(
        r["bytes"] for r in rows
    )
    stages = []
    for e, (v, w, lite) in enumerate(
        zip(a["stages"], a["snapshots"], a["lite"], strict=True), 1
    ):
        r, z = b64decode(v), b64decode(w)
        m = 640 + 320 * ((e - 1) % 4)
        assert len(r) == len(z) == 32768 and word(r, 0) == word(z, 0) == 140013
        assert [word(r, j) for j in (48, 56, 64, 72, 144, 600, 608)] == [
            count,
            count,
            2,
            e,
            0,
            n,
            e,
        ]
        assert word(r, 416, 16) == 0 and word(r, 432, 16) == word(r, 192, 16) + word(
            r, 320, 16
        )
        assert r[m : m + 48] == r[96:144] and r[m + 48 : m + 160] == r[288:400]
        assert r[m + 192 : m + 296] == bytes(104)
        assert (
            word(r, m + 296) == word(z, m + 296) == e
            and r[m : m + 192] == z[m : m + 192]
        )
        assert word(z, m + 288) == count and word(z, m + 304, 16) == word(r, 320, 16)
        entries = [1920 + 48 * i for i in range(count)]
        assert len(set(r[j : j + 32] for j in entries)) == count
        assert all(r[j + 32] == 2 and r[j + 37] == 0 for j in entries)
        offset = 40 + 2 * ((e - 1) % 4)
        quota = bytes(r[j + offset + side] for j in entries for side in (0, 1))
        assert all(
            r[j + 35 + d] <= r[j + offset + d] <= r[j + 33 + d]
            for j in entries
            for d in (0, 1)
        )
        assert all(
            z[j + offset : j + offset + 2] == r[j + offset : j + offset + 2]
            for j in entries
        )
        (t,) = [row for row in rows if row["label"] == f"seal {e}"]
        assert (
            lite["hash"] == hx(r)
            and lite["cu"] == t["cu"]
            and lite["rollback"] == 14006
        )
        assert word(r, 88) >= t["slot"]
        facts = {key: word(z, m + 16 * j, 16) for j, key in enumerate(KEYS)}
        facts.update(quota=hx(quota), balances=balances(r))
        stages.append(
            dict(
                values=facts,
                post=balances(z),
                signature=t["sig"],
                slot=t["slot"],
                lite=lite,
            )
        )
    hashes = []
    for e, images in enumerate([a["initial"], *a["projected"]]):
        ps = [bytearray(b64decode(s)) for s in images]
        assert len(ps) == count
        for j, p in enumerate(ps):
            assert len(p) == 9600 and word(p, 0) == 140014 and p[8:40] == ps[0][8:40]
            assert [word(p, k) for k in (40, 48, 64)] == [j, min(40, n - j * 40), e]
        assert hx(b"".join(p[256:] for p in ps)) == a["digests"][e]
        if mode == "touch" and e == 1:
            # G1 projection finished after the signed payment. Undo that one transfer
            # in the comparison image only, after verifying both actual changes.
            p = ps[0]
            at = 256 + 224 * 5
            for field, prepared, delta in [(80, 160, 10**12), (96, 176, -(10**12))]:
                prior = word(p, at + prepared, 16)
                assert word(p, at + field, 16) == prior + delta
                p[at + field : at + field + 16] = prior.to_bytes(
                    16, "little", signed=True
                )
        hashes.append(hx(b"".join(p[256:] for p in ps)))
    return dict(
        n=n,
        x=a["out"],
        mode=mode,
        hashes=hashes,
        physical=a["digests"],
        stages=stages,
        trace=a["trace"],
        discovered=a["discovered"],
        activity=a["activity"],
        rent=[int(a["rootRent"]), int(a["rent"])],
        wires=hx(wire),
        **group(rows, events),
    )


def run(paths):
    cases = []
    controls = []
    for base in paths:
        events = verify(base)
        for f in base.glob("*-native.json"):
            cases.append(extract(f, events))
        for f in base.glob("*-holds.json"):
            h = json.loads(f.read_text())
            controls.append(dict(obs=h["observations"], **group(h["records"], events)))
    cases.sort(key=lambda c: (c["mode"] != "normal", c["mode"], c["n"], c["x"]))
    print(
        '{"elf":"'
        + ELF
        + '","validator":"'
        + VALIDATOR
        + '","controls":'
        + json.dumps(controls)
        + ',"cases":['
    )
    print(",\n".join(json.dumps(c, separators=(",", ":")) for c in cases))
    print("]}")


if __name__ == "__main__":
    run(map(Path, sys.argv[1:]))
