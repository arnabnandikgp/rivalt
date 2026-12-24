"""Economic replay from matched pairs and generation inputs, independent of SBF page logic."""

from pathlib import Path
from collections import Counter
from functools import lru_cache
from hashlib import sha256
import json
import sys
from collect import HERE, PROGRAM, ELF, VALIDATOR, BATCHES
from route_check import check
from eager import initial, apply, Market, U, digest
from reference import M


def fixture(n):
    rows = initial(n, n, "normal")
    rows[1].cash -= U
    rows[0].cash += U
    rows[(n - 1) // 40 * 40 + 2].cash += U
    for s in rows[:2]:
        s.leg.fill(-s.leg.lots, 70 * U, U)
    return rows


def mask_of_risk(rows, price, index, peer):
    # Exact maintenance on the immediate ledger. No page prefixes or prior receipts.
    maps = [0] * ((len(rows) + 39) // 40)
    m = Market(price, index=index)
    for i, s in enumerate(rows):
        q = s.leg.lots
        health = s.cash + s.leg.claim(m) + (peer if s.kind == 2 else 0)
        risk = abs(q) * price + (100 * U + peer if s.kind == 2 else 0)
        if q and health * 20 <= risk:
            maps[i // 40] |= 1 << (i % 40)
    return maps


def encode(rows, e, route=False):
    pages = []
    for k in range(0, len(rows), 40):
        p = bytearray(9344)
        for j, s in enumerate(rows[k : k + 40]):
            x = s.leg
            values = [
                x.lots,
                x.lots * x.entry,
                x.trading,
                x.funding,
                x.lots * x.checkpoint,
                s.cash,
                s.rights,
                s.kind,
                0,
            ]
            if e:
                values.extend([x.lots, s.cash, s.rights, s.locked, s.locked])
            # The actual seven fees and the earlier flat award were moved after the projection.
            if route and e:
                if k + j == 32:
                    values[5] -= (6 if route == "rolling" else 7) * U
                if k + j == 5:
                    assert not x.lots and s.rights >= U and not s.locked
                    values[5] += U
                    values[6] -= U
            for col, value in enumerate(values):
                assert int(value) == value
                pos = j * 224 + 16 * col
                p[pos : pos + 16] = int(value).to_bytes(16, "little", signed=True)
        pages.append(p)
    return pages


def hash_pages(pages):
    return sha256(b"".join(pages)).hexdigest()


def stairs():
    return [round(80000 * 0.92**j) for j in range(32)]


@lru_cache(None)
def reference(n, x, variant):
    steps = stairs()
    rows = initial(n, x, variant)
    window = variant in ("window", "stair")
    if variant == "stair":
        for k in range(n // 2):
            rows[2 * k].cash = (
                12000 if k % 32 == 0 else 100000 - steps[k % 32] - 20
            ) * M
    hashes = [digest(rows, False)]
    vault = sum(s.cash + s.rights for s in rows) + 11 * U
    insurance = 11 * U
    cap = 7 * U
    free = 0
    dust = 0
    if not window:
        rows[1].cash -= U
        free += U
        rows[0].cash += U
        rows[(n - 1) // 40 * 40 + 2].cash += U
        vault += 2 * U
        for s in rows[:2]:
            s.leg.fill(-s.leg.lots, 70 * U, U)
    prices = [(70 * U, U, 2 * U), (24 * U, -U // 2, 3 * U)]
    if window:
        prices = [
            (p * M, 0, U)
            for p in (
                steps if variant == "stair" else [80000, 65000, 50000, 35000, 20000]
            )
        ]
    if variant == "route":
        prices = prices[:1]
    if variant == "rolling":
        prices[1] = (24001 * M, -U // 2, 3 * U)
    fees = 0
    answers = []
    risk = []
    intermediate = None
    if variant == "team":
        raw = encode(rows, 0)
    for e, (px, idx, peer) in enumerate(prices, 1):
        if variant == "rolling" and e == 2:
            rows[32].cash -= 6 * U
            rows[5].cash += U
            rows[5].rights -= U
            vault += 3 * U
            free += 2 * U
            fees += 7 * U
        item = apply(rows, Market(px, index=idx), peer, min(insurance, cap))
        insurance -= item["draw"]
        cap -= item["draw"]
        dust += item["dust"]
        cash = sum(s.cash for s in rows)
        reserve = sum(s.rights for s in rows) + dust
        assert all(0 <= s.locked <= s.rights for s in rows)
        assert cash + reserve + insurance + free + fees == vault
        answers.append((item, [vault, cash, reserve, insurance, cap, fees, 0, free]))
        if variant == "team" and e == 1:
            risk = mask_of_risk(rows, *prices[1])
            applied = encode(rows, 1)
            # First page applied only group eight. Last page remained entirely inactive.
            raw[0][32 * 224 : 36 * 224] = applied[0][32 * 224 : 36 * 224]
            intermediate = hash_pages([raw[0], *applied[1:-1], raw[-1]])
        hashes.append(
            hash_pages(encode(rows, e, variant))
            if variant in ("route", "rolling") and e == 1
            else digest(rows, True)
        )
    return hashes, answers, risk, intermediate


def classify(b, dust):
    b = b.copy()
    b[2] -= dust
    b[6] += dust
    assert b[0] == b[1] + b[2] + b[3] + b[5] + b[6] + b[7]
    return b


def route(obs):
    assert len(obs) == 7
    q = 0
    for j, (pair, delta) in enumerate(zip(obs, [1, 1, -1, -2, 1, 1, -1], strict=True)):
        q += delta
        for side, leg in enumerate(pair):
            pos = q * (1 - 2 * side)
            c = (120976 if side else 27552 - (j + 1) * 1000) * M
            tick = (69 * U * pos - c) // (U * pos) if pos else -(1 << 63)
            assert list(map(int, leg)) == [pos, 70 * U * pos, U * pos, c, tick]
    assert q == 0


def sweep(c):
    # A price update must preserve the exact totals of the current reviewed subset.
    rows = fixture(c["n"])
    pages = (len(rows) + 39) // 40
    cache = {}
    for remaining, px, revision, g, d, t in c["extra"]["moves"]:
        if px not in cache:
            m = Market(px * M, index=U)
            by_page = []
            for k in range(0, len(rows), 40):
                face = short = receipts = 0
                for s in rows[k : k + 40]:
                    claim = s.leg.claim(m)
                    fc = min(s.cash, max(0, -s.leg.pending(m.index) - s.leg.funding))
                    positive = max(0, claim + fc)
                    gap = max(0, -s.cash - claim)
                    face += positive
                    short += gap
                    receipts += positive - gap - claim
                by_page.append((face, short, receipts))
            cache[px] = by_page
        assert [
            sum(v[j] for v in cache[px][: pages - remaining]) for j in range(3)
        ] == list(map(int, [g, d, t]))
    assert set(cache) == {60000, 70000, 80000}


def verify_case(c):
    mode = c["mode"]
    n = c["n"]
    x = c["x"]
    team = mode in ("workers", "serial")
    early = team or mode == "early"
    variant = (
        "team"
        if team
        else mode
        if mode in ("route", "rolling", "window", "stair")
        else "normal"
    )
    hashes, answers, risk, mixed = reference(n, x, variant)
    assert hashes == c["hashes"], (c["run"], n)
    groups = c["groups"]
    failed = c["refused"]
    assert c["tx"] == sum(v[0] for v in groups.values())
    assert groups["refused"][0] == sum(v[1] for v in failed.values())
    assert min(c["events"][k] for k in ("admitted", "assigned", "worker")) >= c["tx"]
    if mode in ("stair", "window"):
        assert failed["history full"] == [14016, 3 if mode == "stair" else 1]
    if mode == "live":
        assert failed["outside"] == failed["boundary"] == [14021, 1]
        moves = c["extra"]["moves"]
        count = 21 if c["run"] == "sweep15" else 6
        assert len(moves) == count and moves[-1][:2] == [0, 70000]
        assert groups["move"][0] == count and moves[0][0] > 0
        if count == 21:
            assert failed["old funding"] == [14007, 1]
            sweep(c)
    if mode == "rolling":
        assert failed["obsolete review"] == [14007, 1]
        if c["run"] == "orders15":
            assert c["extra"]["orders"] and failed["reserved release"] == [14009, 1]
            assert all(groups[name][0] == 2 for name in ("replace", "expire", "cancel"))
    if mode == "active":
        assert (
            failed["missed seal"] == [14008, 4]
            and c["activity"][1:] == [[250, 0, 1]] * 4
        )
    if team:
        if c["run"] == "rebound15":
            rows = fixture(n)
            apply(rows, Market(70 * U, index=U), 2 * U, 7 * U)
            assert mask_of_risk(rows, 200 * U, 2 * U, 3 * U) == c["extra"]["rebound"]
        assert mixed == c["extra"]["intermediate"]
        assert risk == c["extra"]["risk"] and any(risk)
        assert c["extra"]["resumed"][1:] == [len(risk), 256]
        assert failed["future group"] == failed["duplicate group"] == [14016, 1]
        for label, stats in c["schedule"].items():
            assert sum(stats["assigned"].values()) == groups[label][0]
    if mode in ("route", "rolling"):
        route(c["extra"]["observed"])
        assert failed["raw route"] == [14016, 1] and failed["touch rollback"] == [
            14007,
            1,
        ]
    residue = [0]
    for e, (stage, (expected, opening)) in enumerate(
        zip(c["stages"], answers, strict=True), 1
    ):
        assert expected == stage["values"], (c["run"], e)
        assert failed[f"repeat {e}"] == failed[f"rollback {e}"] == [14006, 1]
        assert (
            stage["lite"]["cu"] == groups[f"seal {e}"][1]
            and stage["lite"]["rollback"] == 14006
        )
        before = e - 1 if early else max(0, e - 4)
        assert classify(opening, residue[before]) == stage["seal"]
        residue.append(residue[-1] + expected["dust"])
        last = e if early else min(len(answers), e + 3)
        after = classify(answers[last - 1][1], residue[-1])
        if mode == "route":
            after[0] += 2 * U
            after[7] += 2 * U
            after[1] -= 6 * U
            after[2] -= U
            after[5] += 7 * U
        assert after == stage["after"], (mode, e, after, stage["after"])
    return dict(
        run=c["run"],
        n=n,
        x=x,
        mode=mode,
        tx=c["tx"],
        rejected=groups["refused"][0],
        seals=len(answers),
        first=c["timing"]["seal 1"]["cu"],
        total=sum(t[1] for t in groups.values()),
        peak=max(t[2] for t in groups.values()),
        max_bytes=max(t[3] for t in groups.values()),
        keys=max(t[4] for t in groups.values()),
        due=sum(v.bit_count() for v in risk),
        matched=sum(v["need_long"] + v["need_short"] for v, b in answers),
        dust=residue[-1],
    )


def run(source, complete=True):
    assert [source[k] for k in ("program", "parent", "validator")] == [
        PROGRAM,
        ELF,
        VALIDATOR,
    ]
    check(source["bridge"])
    cases = source["cases"]
    if complete:
        assert Counter(c["run"] for c in cases) == BATCHES
    out = [verify_case(c) for c in cases]
    ids = [s["sig"] for c in cases for s in c["stages"]]
    assert len(ids) == len(set(ids))
    summary = {}
    for part in ("parent", "candidate"):
        sub = [r for r in out if r["run"].startswith("p15") == (part == "parent")]
        summary[part] = {
            k: sum(t[k] for t in sub) for k in ["n", "tx", "rejected", "seals"]
        }
        summary[part]["trials"] = len(sub)
    return dict(summary=summary, results=out)


if __name__ == "__main__":
    f = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "evidence/native.json"
    print(
        json.dumps(
            run(json.loads(f.read_text()), "--partial" not in sys.argv), indent=2
        )
    )
