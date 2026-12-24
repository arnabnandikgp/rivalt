"""Find which economic preconditions survive outside the signed book family, on the host."""

from collections import Counter
import json
import sys
from reference import HERE, U, SIZES, Market

sys.path.insert(0, str(HERE.parent / "gpr12"))
from books import make, MARKS, eager
from deferred import terms


def evaluate(rows, px, rate):
    m = Market(px, index=rate)
    offers = {1: [], -1: []}
    need = Counter()
    gross = gap = collected = 0
    maker_debt = 0
    survivors = {}
    for s in rows:
        g, d, c, ok = eager(s, m)
        # Protected prior face is excluded from current income in both methods.
        k = (s.q, s.entry * s.q, s.trade, s.cp * s.q + s.funding, s.cash, 0)
        assert (g, d, c) == terms(k, px, rate)[:3]
        gross += g
        gap += d
        collected += c
        if not s.q:
            continue
        side = 1 if s.q > 0 else -1
        if d:
            maker_debt += int(s.kind == "maker")
            need[side] += abs(s.q)
        else:
            survivors[s.key] = (abs(s.q), s.cash - c)
            if ok:
                offers[side].append((s.key, abs(s.q), s.kind == "maker"))
    assert gross == gap + collected

    def classify(allow_maker):
        if not gap:
            return "no deficit"
        if maker_debt and not allow_maker:
            return "maker deficit"
        if gap <= 7 * U:
            return "covered by allowance"
        left = survivors.copy()
        for side in (-1, 1):
            count = need[-side]
            for key, qty, maker in sorted(offers[side]):
                if not count:
                    break
                if maker and not allow_maker:
                    continue
                matched = min(count, qty)
                count -= matched
                left[key] = (qty - matched, left[key][1])
            if count:
                return "short capacity"
        if any(lots and 20 * cash <= lots * px for lots, cash in left.values()):
            return "weak survivor"
        return "passes economic screen"

    return [classify(a) for a in (False, True)]


def run():
    policies = ["trader", "with_makers"]
    totals = {p: Counter() for p in policies}
    cases = []
    for n in SIZES:
        for x in (0, 1, n // 100, n // 20, n // 4, n):
            rows = make(n, x)
            outcomes = [evaluate(rows, m * U, f * U) for m, f in MARKS]
            cases.append(dict(n=n, varied=x, results=outcomes))
            for result in outcomes:
                for k, v in zip(policies, result):
                    totals[k][v] += 1
    assert all(sum(v.values()) == 144 for v in totals.values())
    return dict(marks=MARKS, counts=totals, cases=cases)


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
