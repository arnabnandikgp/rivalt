"""Optional memoized valuation + sealed ratio and age cutoff. Host only."""

from collections import defaultdict
from itertools import chain
import json
from reference import CASES, HERE, Leg, U, digest, opening


def terms(key, px, rate):
    q, basis, history, checkpoint, cash, kind = key
    trade = q * px - basis + history
    due = q * rate - checkpoint
    paid = max(0, min(cash, due))
    gain = max(0, trade - due + paid)
    gap = max(0, due - trade - cash)
    collected = gain - gap - trade + due
    eligible = (
        kind in (0, 4) and q * px >= basis and (cash + trade - due) * 20 > abs(q) * px
    )
    return gain, gap, collected, abs(q) if gap else 0, abs(q) if eligible else 0


def case(n, x, expected):
    rows = opening(n, x)
    rows[1].cash -= U
    rows[0].cash += U
    rows[(n - 1) // 40 * 40 + 2].cash += U
    for s in rows[:2]:
        s.leg.fill(-s.leg.lots, 70 * U, U)
    result = []
    for seq, (px, rate) in enumerate(((70 * U, U), (24 * U, -U // 2))):
        keys = []
        for s in rows:
            leg = s.leg
            keys.append(
                (
                    leg.lots,
                    leg.lots * leg.entry,
                    leg.trading,
                    leg.lots * leg.checkpoint + leg.funding,
                    s.cash,
                    s.kind,
                )
            )
        full = [terms(k, px, rate) for k in keys]
        counts = {}
        for kind in ("off", "on", "half", "invalid"):
            # Invalidation removes scope memberships. Unknown scopes always run exactly.
            cells = defaultdict(list)
            tail = []
            for i, k in enumerate(keys):
                if kind in ("off", "invalid") or (kind == "half" and (i // 40) % 2):
                    tail.append(i)
                else:
                    cells[k].append(i)
            cache = [None] * n
            sums = [0] * 5
            for k, indices in chain(cells.items(), ((keys[i], [i]) for i in tail)):
                v = terms(k, px, rate)
                for i in indices:
                    cache[i] = v
                for i, item in enumerate(v):
                    sums[i] += len(indices) * item
            assert cache == full
            gross, gap, collections, need, capacity = sums
            assert gross == collections + gap
            assert all(
                (not d or q[0] >= 0) and (not a or q[0] <= 0)
                for q, (_, _, _, d, a) in zip(keys, cache)
            )
            assert need <= capacity
            counts[kind] = len(cells) + len(tail)
        # The hypothetical commit ring-fences the full budget, including all eventual dust.
        # Use a single-side threshold only where a live review has also proved survivor health.
        draw = 7 * U if seq == 0 else 0
        assert gap > draw
        budget = collections + draw
        reserve = budget
        prefix = 0
        groups = defaultdict(list)
        for i, (s, v) in enumerate(zip(rows, full)):
            g, _, take, debtor, offer = v
            closed = debtor + min(max(0, need - prefix), offer)
            prefix += offer
            q = s.leg.lots
            left = abs(q) - closed
            clear = g if not q else g * closed // abs(q)
            groups[s.owner].append((g, clear, left))
            s.cash -= take
            other = (102 + seq) * U if s.kind == 2 else 0
            assert not (left or other) or 20 * s.cash > left * px + other
            s.leg = Leg(
                -left if q < 0 else left, px if left else 0, rate if left else 0
            )
        assert sum(s.leg.lots for s in rows) == 0
        issued = set()
        for owner in chain(reversed(groups), groups):
            if owner in issued:
                continue
            issued.add(owner)
            legs = groups[owner]
            award = sum(v[0] for v in legs) * budget // gross
            unlock = sum(v[1] for v in legs) * budget // gross
            assert 0 <= unlock <= award <= reserve
            reserve -= award
            account = rows[owner]
            if all(not v[2] for v in legs):
                account.locked = 0
            account.rights += award
            account.locked += award - unlock
        assert (
            int(reserve) == reserve
            and len(issued) == len(groups)
            and 0 <= reserve < len(groups)
        )
        assert digest(rows, True) == expected[seq + 1]
        result.append(
            dict(term_evaluations=counts, owners=len(issued), dust=int(reserve))
        )
    return result


def run():
    native = json.loads((HERE / "evidence/native.json").read_text())["cases"]
    result = []
    for (n, x), obs in zip(CASES, native[:-1], strict=True):
        assert (n, x) == (obs["n"], obs["varied"])
        result.append(dict(n=n, varied=x, stages=case(n, x, obs["digests"])))
    return result


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
