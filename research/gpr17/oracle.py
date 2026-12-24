"""Independent P01 legs and exact allocations. No Rust-derived expected values."""

import csv
import hashlib
import json
import sys
from collections import Counter
from fractions import Fraction as F
from itertools import product
from pathlib import Path
from math import floor

from matrix import VECTORS

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "tests/reference"))
from ledger import Leg, Market  # noqa: E402

U = 10**12
if not __debug__:
    raise RuntimeError("Enable assertions")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(path, obj):
    path.parent.mkdir(exist_ok=True, parents=True)
    path.write_text(json.dumps(obj, sort_keys=True, indent=2) + "\n")


def claim(q, entry, mark, index=0):
    leg = Leg()
    leg.fill(q, entry, 0)
    return leg.claim(Market(mark, index=index))


def distribute(faces, cash):
    gross = sum(faces)
    assert 0 <= cash <= gross
    paid = [floor(F(f * cash, gross)) for f in faces] if gross else [0] * len(faces)
    assert 0 <= cash - sum(paid) < max(1, len(faces))
    return paid, cash - sum(paid)


def search(positions, needs, offers, receivers):
    """Enumerate one unit at a time. Each distressed unit must be assigned once.
    Offers and capacities have already passed eligibility for this direction.
    Receivers may accept both sides only if independently pre-allocated.
    """
    assert sum(1 for q in positions if q) <= 6 and sum(positions) == 0
    assert all(abs(q) <= 2 for q in positions)
    units = [i for i in needs for _ in range(abs(positions[i]))]
    choices = []
    for i in units:
        choices.append(
            [("offset", k) for k in offers if positions[k] * positions[i] < 0]
            + [
                ("receiver", k)
                for k, (sign, cap) in enumerate(receivers)
                if sign * positions[i] > 0 and cap
            ]
        )
    for match in product(*choices):
        count = Counter(match)
        if any(
            n > (abs(positions[k]) if t == "offset" else receivers[k][1])
            for (t, k), n in count.items()
        ):
            continue
        after = list(positions) + [0] * len(receivers)
        for i, (t, k) in zip(units, match):
            direction = 1 if positions[i] > 0 else -1
            after[i] -= direction
            after[k if t == "offset" else len(positions) + k] += direction
        assert sum(after) == 0 and all(after[i] == 0 for i in needs)
        yield after, match


def anchors():
    out = []
    for side, second, timing in product(
        (1, -1), (False, True), ("early", "hold", "late")
    ):

        def p(v):
            return (100 + side * (v - 100)) * U

        # A B D R. The previous funded takeover contributes eleven.
        amounts = [
            int(claim(q * side, p(entry), p(67)))
            for q, entry in [(1, 89), (-1, 100), (-1, 89), (1, 89)]
        ]
        assert sum(amounts) == 11 * U
        pool = 11 * U + min(-amounts[0], 12 * U) + min(-amounts[3], 30 * U)
        (b, d), dust = distribute([amounts[1], amounts[2]], pool)
        assert (b, d, dust) == (27 * U, 18 * U, 0)
        funding = side * 115 * U // 10000
        mark = p(79) + funding
        signed = [
            int(claim(q * side, p(67), mark, funding))
            for q in [-1, -1, 1, 1] + ([-1, 1] if second else [])
        ]
        assert sum(signed) == 0 and signed[1] == -12 * U
        health = 10 * U + d + signed[1]
        assert 20 * health > mark and 20 * (health - d) < mark
        for diff in [-1, 0, 1]:
            assert (20 * (mark // 20 + diff) > mark) == (diff > 0)
        old = b if timing == "late" else 0
        row = dict(
            direction=side,
            independent_loss=second,
            b_payment=timing,
            first=[b, d],
            rebased_equity=health,
            mm=mark // 20,
        )
        if second:
            # Named journal deltas by operation in units, checked at every boundary.
            t = s = old + d
            x = 0
            actions = []

            def post(kind, dt, ds, dx):
                nonlocal t, s, x
                t += dt
                s += ds
                x += dx
                assert t - s + x == 0
                actions.append([kind, dt, ds, dx])

            cash = [
                (18 if side == 1 else 19) * U,
                10 * U,
                8 * U,
                20 * U,
                10 * U,
                20 * U,
            ]
            custody = sum(cash) + s
            free = 0
            for i, v in enumerate(signed):
                if v >= 0:
                    continue
                paid = min(-v, cash[i])
                cash[i] -= paid
                free += paid
                post("cash", paid, paid, 0)
                if i == 1:
                    used = min(-v - paid, d)
                    free += used
                    d -= used
                    post("move pledge", 0, 0, 0)
                    assert used == 2 * U
                assert sum(cash) + free + old + d == custody
            faces = [v for v in signed if v > 0]
            awards, dust = distribute(faces, free)
            short = sum(faces) - free
            post("write off", short, 0, -short)
            post("impair", sum(awards) - sum(faces), 0, sum(faces) - sum(awards))
            assert x == dust == 1 and d == 16 * U and free == 34 * U and short == 2 * U
            assert t == old + d + sum(awards) and s == t + dust
            if old:
                post("prior flat", -old, -old, 0)
            assert s == 50 * U
            row.update(remaining=d, awards=awards, dust=dust, actions=actions)
        out.append(row)
    return out


def vectors():
    a = anchors()
    out = {"rebound": a[:3] + a[6:9], "true_second": a[3:6] + a[9:]}
    for paid in [0, 20]:
        balance = 20 - paid
        assert balance + paid == 20
        assert max(0, 9 - 0) == 9
    out["protected_flat"] = dict(protected=20, independent_debt=9)
    cumulative = [floor(F(5 * i, 3)) for i in range(4)]
    assert cumulative == [0, 1, 3, 5] and sum([1, 2]) == cumulative[2]
    leg = Leg(3, 10)
    leg.fill(-4, 10, 0)
    assert leg.lots == -1 and leg.trading == 0
    out["partial_flip"] = dict(cumulative=cumulative, reverse_backing=0)
    released = [[max(0, h - fee) for h in (2, 1)] for fee in (0, 1)]
    assert released == [[2, 1], [1, 0]]
    out["two_vintages"] = released
    out["old_vs_new"] = {
        key: int(key == "same") for key in ("same", "other", "addition", "fee")
    }
    merged = distribute([2, 1], 2)
    split = distribute([1, 1, 1], 2)
    assert merged == ([1, 0], 1) and split == ([0, 0, 0], 2)
    out["owner_split"] = dict(merged=merged, split=split, source=[0, 1])
    debts = [F(2, 5), F(1, 2)]
    dust = 1 - sum(debts)
    assert dust == F(1, 10) and floor(sum(debts)) == 0
    out["fractional"] = dict(
        pools=[int(x * U) for x in debts], unassigned_units=int(dust * U)
    )
    out["reserve_peer"] = [
        dict(
            authorized=auth,
            spent=int(auth),
            reservation=1 - int(auth),
            stale_after_cancel=False,
        )
        for auth in (False, True)
    ]
    out["cross_shock"] = [100 - 80 + v - 75 for v in (60, 50, 0)]
    assert out["cross_shock"] == [5, -5, -55]
    out["funded_first"] = [
        dict(
            draw=min(9, limit, balance),
            transfer=state == "active",
            state=state,
            limit=limit,
            balance=balance,
        )
        for (limit, balance), state in product(
            [(12, 12), (4, 12), (12, 3), (12, 0)], ["active", "full", "exiting"]
        )
    ]
    assert not list(search([1, -1], [0], [], []))
    assert len(list(search([1, -1], [0], [1], []))) == 1
    out["no_exit"] = {
        k: ["hold", "recheck"]
        for k in ["no eligible opposite", "weak survivor", "incomplete membership"]
    }
    out["flat_debt"] = dict(
        award=distribute([5, 4], 6), forced=0, protected_principal=20, refund=1
    )
    opts = list(search([1, -1, -1, -1, 2], [0], [1, 2, 3], []))
    assert len(opts) == 3
    out["exposure_only"] = dict(eligible=len(opts), impairment=distribute([1] * 3, 3))
    assert set(out) == set(VECTORS)
    return out


def grid(path):
    tally = Counter()
    boundary = {}
    eth = [int(claim(q, p, 80)) for q, p in [(1, 100), (-1, 100), (1, 60), (-1, 60)]]
    assert eth == [-20, 20, 20, -20]
    assert sum(eth) == 0
    # At this cut B is the only eligible winner opposite the defaulter.
    plans = list(
        search([1, -1, 1, -1], [0], [i for i, v in enumerate(eth) if v > 0], [])
    )
    assert len(plans) == 1 and plans[0][0] == [0, 0, 1, -1]
    assert list(search([1, -1], [0], [], [(1, 1)])) == [
        ([0, -1, 1], (("receiver", 0),))
    ]
    with path.open() as f:
        for row, (cash, btc, loss) in zip(
            csv.DictReader(f),
            product(range(20, 41), range(70, 101), range(1, 11)),
            strict=True,
        ):
            assert [int(row[k]) for k in ["cash", "btc", "loss"]] == [cash, btc, loss]
            (b, x), dust = distribute([20 * U, 20 * U], (20 - loss + 20) * U)
            assert b == x and dust == 0
            open_btc = claim(1, 100, btc)
            assert open_btc + claim(-1, 100, btc) == 0
            # Independent constrained allocation. The surviving ETH leg covers its
            # entire own maintenance. BTC still needs its loss and maintenance.
            assert x > 4 * U
            residual = cash + open_btc
            slack = residual - F(btc, 20)
            before = slack + 20 - 4
            impaired = slack + F(x, U) - 4
            assert before > 0
            for k, v in zip(
                ["original", "after_haircut", "restricted", "pledge"],
                [before, impaired, slack, F(x, U)],
            ):
                assert 100 * v == int(row[k]), (row, k, v)
            assert row["choice"] == ("continue" if slack > 0 else "hold")
            revised = "keep" if slack > 0 else "move" if residual > 0 else "hold"
            assert row["revised"] == revised
            tally[revised] += 1
            if slack <= 0:
                tally[
                    "still_positive_without_cap"
                    if impaired > 0
                    else "haircut_alone_sufficient"
                ] += 1
                if revised == "move" and impaired > 0:
                    tally["extra_forced_input_healthy_and_positive_after_haircut"] += 1
            if cash == 30 and loss == 10 and btc <= 75:
                boundary[btc] = row
    return dict(rows=6510, digest=digest(path), counts=tally, neighborhood=boundary)


if __name__ == "__main__":
    work = Path(sys.argv[1])
    write(work / "vectors.json", vectors())
    result = grid(work / "host.csv")
    write(work / "grid.json", result)
    print(result["counts"])
