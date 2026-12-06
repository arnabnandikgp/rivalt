"""Deterministic preview/landing books and independent integer financial audit."""

from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
import random
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "phase3"))
from oracle import participant, Refusal, S


class Engine:
    def __init__(self):
        self.proc = subprocess.Popen(
            [HERE / "target/release/finance"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        self.sdk = subprocess.Popen(
            ["node", "--import", "tsx", str(HERE / "sdk.ts")],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
            bufsize=1,
        )

    def line(self, text, sdk=False):
        p = self.sdk if sdk else self.proc
        p.stdin.write(text + "\n")
        p.stdin.flush()
        row = p.stdout.readline()
        if not row:
            raise RuntimeError("child ended: " + str(p.poll()))
        return row.strip()

    def close(self):
        for p in (self.proc, self.sdk):
            p.stdin.close()
            assert p.wait() == 0


def encode(s):
    return ",".join(map(str, s))


def projection(spec, maker, buy, z, gross):
    q, cash, res, fraction, credit, n, cap, held = spec
    rows = [(q, 999 * S * q, q, credit * S, 0)]
    for i in range(1, n):
        size = int(i % 3 == 0)
        rows.append((size, size * 47 * S, size, (i % 7 - 3) * S, 0))
    return participant(
        rows,
        [1000 * S] + [47 * S] * (n - 1),
        3,
        cash,
        fraction * S // 100,
        res,
        0,
        cap,
        200 if maker else 0,
        [0] if held else [],
        (-1 if maker == buy else 1) * z,
        gross,
        0 if maker else (gross + 4999) // 5000,
    )[0]


@lru_cache(maxsize=131072)
def independent(spec, maker, buy, z, gross):
    try:
        return projection(spec, maker, buy, z, gross)
    except Refusal:
        return None


def table(e, s, maker, buy, q, points, audit=True):
    mask = e.line(
        f"{'P' if maker else 'T'} {int(buy)} {q} {encode(s)} "
        + " ".join(f"{z}:{g}" for z, g in points)
    )
    assert len(mask) == len(points)
    if audit:
        assert all(
            (c == "1") == (independent(s, maker, buy, z, g) is not None)
            for c, (z, g) in zip(mask, points)
        )
    return {z if maker else g for c, (z, g) in zip(mask, points) if c == "1"}


@dataclass
class Book:
    id: int
    kind: str
    spec: tuple
    raw: dict
    accepted: set
    domain: range


def bounds(s, buy, q):
    old, _, _, _, _, _, cap, held = s
    d = -1 if buy else 1
    lo = max(1, -cap - d * old)
    hi = min(q, cap - d * old)
    if held:
        hi = min(hi, abs(old)) if d * old < 0 else 0
    return range(lo, hi + 1)


def make(e, seed, n, q, rows, buy, drift, population):
    books = []
    for i in range(1, n + 1):
        rng = random.Random(seed * 5003 + i * 71)
        kind = (
            population
            if population != "mixed"
            else ["ladder", "spline", "scalar", "batch", "sparse"][(i + seed) % 5]
        )
        inventory = rng.randint(-5, 5)
        cash = rng.choice([120, 240, 600, 3000, 9000])
        cap = rng.choice([3, 5, 9, 14, 32])
        depth = rng.randint(3, q + 3)
        credit = rng.choice([-80, 0, 15, 90])
        res = rng.randrange(min(100, cash))
        fraction = rng.randrange(100)
        held = int(i % 11 == 0)
        spec = (inventory, cash, res, fraction, credit, 1, cap, held)
        anchor = 1000 + rng.randint(-14, 14)
        spread = rng.randint(0, 6)
        slope = rng.randint(0, 3)
        step = rng.randint(2, 7)
        strategic = rng.sample(range(1, q + 1), min(q, 5))
        luck = rng.randint(-1, 1)
        mover = random.Random(seed * 8719 + i * 917)
        if drift and mover.random() < 0.35:
            anchor += mover.randint(-30, 30)
            depth = max(1, depth + mover.randint(-4, 4))
            if i % 3 == 0:
                spec = (inventory + luck, cash, res, fraction, credit, 1, cap, held)
            if i % 4 == 0:
                strategic = sorted(set(strategic[1:] + [mover.randint(1, q)]))
        side = 1 if buy else -1
        raw = {}
        for z in range(1, min(depth, q) + 1):
            if kind == "sparse" and z not in strategic:
                continue
            if kind in ("scalar", "batch") and (z + i + seed) % 7 == 0:
                continue
            # Exact whole-lot integrated amounts. Live strategies may quote a block discount.
            impact = (
                slope * z * (z - 1) // 2
                if kind == "spline"
                else sum((j // step) * slope for j in range(z))
            )
            rebate = (
                8 * z if kind in ("scalar", "batch", "sparse") and z in strategic else 0
            )
            raw[z] = z * anchor + side * (spread * z + impact - rebate)
        accepted = table(e, spec, True, buy, q, list(raw.items())) if raw else set()
        books.append(Book(i, kind, spec, raw, accepted, bounds(spec, buy, q)))
    return books


def admission(e, trader, buy, q, books):
    # Certify every integer aggregate in an enclosing box, including fee steps.
    from fractions import Fraction

    values = [Fraction(g, z) for b in books for z, g in b.raw.items()]
    if not values:
        return set(), True
    lo = int(q * min(values))
    hi = -((-q * max(values)) // 1)
    points = [(q, g) for g in range(lo, hi + 1)]
    admitted = table(e, trader, False, buy, q, points, audit=False)
    # Independent audit of every selected trader state is performed by final().
    return admitted, len(admitted) == len(points)


def final(e, trader, buy, q, books, route, fee_cap, net_bound):
    by_id = {b.id: b for b in books}
    g = sum(by_id[i].raw[z] for i, z in route)
    text = f"W {int(buy)} {q} {encode(trader)} {fee_cap} {net_bound} "
    parties = [independent(trader, False, buy, q, g)]
    args = []
    for i, z in route:
        b = by_id[i]
        parties.append(independent(b.spec, True, buy, z, b.raw[z]))
        args.append(f"{i}:{z}:{b.raw[z]}/{encode(b.spec)}")
    got = e.line(text + " ".join(args))
    assert not got.startswith("ERR"), (text, args, got)
    assert [tuple(map(int, p.split(","))) for p in got.split()] == parties
    return len(parties)
