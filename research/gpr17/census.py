"""Reprice GPR15's 144 books. Compare explicit attachment assumptions separately."""

from collections import Counter
import sys
from pathlib import Path
from oracle import HERE, U, Market, write

sys.path.insert(0, str(HERE.parent / "gpr13"))
from stress import evaluate, eager, make, MARKS, SIZES


def screen(rows, values, p, attach, draw, diagnostic=None):
    demand = Counter()
    left = {}
    total = paid = debt = 0
    for r, (face, gap, collected, eligible) in zip(rows, values, strict=True):
        # Prior Scope has no vintage field. Full attachment is a sensitivity only.
        h = r.prior if attach and r.q else 0
        used = min(gap, h)
        total += face
        debt += gap - used
        paid += collected + used
        if not r.q:
            continue
        side = 1 if r.q > 0 else -1
        if gap > used:
            demand[-side] += abs(r.q)
        else:
            left[r.key] = (
                r,
                side,
                face,
                h - used,
                r.cash - collected,
                eligible
                or (
                    20 * (r.cash - collected + face + h - used) > abs(r.q) * p
                    and r.q * (p - r.entry) >= 0
                ),
            )
    assert total == paid + debt
    if debt == 0:
        return "no deficit"
    if debt <= draw:
        return "covered by allowance"
    # Scope keys represent separate mandates for this sensitivity. No inference
    # about merging beneficial owners or actual priority from book arrival order.
    weak = False
    blocked = preexisting = 0
    for k in sorted(left):
        r, side, face, prior, active, ok = left[k]
        qty = abs(r.q)
        matched = min(demand[side], qty) if ok else 0
        demand[side] -= matched
        if matched == qty:
            continue
        award = face * (paid + draw) // total
        locked = prior - prior * matched // qty + award - award * matched // qty
        if 20 * (active + locked) <= (qty - matched) * p:
            weak = True
            if not ok:
                blocked += 1
                if 20 * (active + face + prior) <= qty * p:
                    preexisting += 1
    if diagnostic is not None:
        diagnostic.update(ineligible_weak=blocked, already_weak=preexisting)
    if any(demand.values()):
        return "short capacity"
    return "weak survivor" if weak else "passes economic screen"


def run():
    results = []
    for n in SIZES:
        for x in (0, 1, n // 100, n // 20, n // 4, n):
            rows = sorted(make(n, x), key=lambda r: r.key)
            for mark, rate in MARKS:
                p = mark * U
                m = Market(p, index=rate * U)
                old = evaluate(rows, p, rate * U)
                values = [eager(r, m) for r in rows]
                row = {
                    "n": n,
                    "exceptions": x,
                    "price": mark,
                    "funding": rate,
                    "old": old[1],
                    "trader": old[0],
                }
                for name, attach, draw in [
                    ("current", False, 7),
                    ("attached", True, 7),
                    ("zero_draw", False, 0),
                ]:
                    row[name] = screen(
                        rows,
                        values,
                        p,
                        attach,
                        draw * U,
                        row if name == "current" else None,
                    )
                row["full_cash_needed_units"] = sum(v[1] for v in values)
                assert screen(
                    rows, values, p, False, row["full_cash_needed_units"]
                ) in ("covered by allowance", "no deficit")
                results.append(row)
    summary = {
        k: Counter(r[k] for r in results)
        for k in ["old", "trader", "current", "attached", "zero_draw"]
    }
    weak = {
        k: Counter(r[k] for r in results if r["old"] == "weak survivor")
        for k in ["current", "attached", "zero_draw"]
    }
    assert len(results) == 144 and summary["old"] == {
        "weak survivor": 70,
        "passes economic screen": 33,
        "short capacity": 11,
        "no deficit": 28,
        "covered by allowance": 2,
    }
    subset = [
        r
        for r in results
        if r["old"] == "weak survivor" and r["current"] == "weak survivor"
    ]
    veto = Counter(
        "preexisting"
        if r["already_weak"]
        else "ineligible"
        if r["ineligible_weak"]
        else "undetermined"
        for r in subset
    )
    print(weak, veto)
    write(
        Path(sys.argv[1]) / "census.json",
        dict(
            summary=summary,
            previously_weak=weak,
            ineligible_blocker=veto,
            cases=results,
        ),
    )


if __name__ == "__main__":
    run()
