"""Host interleavings. Source coefficients may be cached, spending decisions may not."""

from collections import Counter
from copy import deepcopy
from fractions import Fraction as Q
import json
from random import Random
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Ledger, Rejected, SCALE as S  # noqa: E402


def setup():
    w = Ledger({0: 120 * S, 1: 120 * S})
    for owner, amount in (
        ("A", 33),
        ("short1", 80),
        ("short2", 80),
        ("long", 75),
        ("short", 70),
        ("buyer", 100),
        ("seller", 80),
    ):
        w.apply("create_isolated", owner, 1)
        w.apply("deposit", owner, amount)
    for k in ("short1", "short2"):
        w.apply("fill", "A", k, 1, 1, 120 * S, 2)
    for a, b in (("long", "short"), ("buyer", "seller")):
        w.apply("fill", a, b, 1, 1, 120 * S, 2)
    w.apply("deposit", "shared", 200)
    for i in range(2):
        w.apply("create_isolated", i, i)
        w.apply("deposit", i, 100)
        w.apply("fill", "shared", i, i, 1, 120 * S, 2)
    w.apply("mark", 1, 90 * S, 0)
    w.apply("record_default", "A", 1)
    w.apply("insurance_top_up", 1, 30)
    w.apply("set_initial_insurance_limit", 1, 5)
    return w


def source(a):
    return a.cash - a.reserved, tuple(
        (i, p.lots, p.lots * p.entry, p.trading + p.funding + p.lots * p.checkpoint)
        for i, p in sorted(a.legs.items())
    )


def evaluate(rows, versions, snap):
    if set(rows) != set(versions):
        return None
    forecast = {}
    for owner, (v, (free, legs)) in rows.items():
        if versions[owner] != v:
            return None
        for i, q, b, u in legs:
            if i not in snap:
                return None
            p, f = snap[i]
            gain = q * p - b
            realized = u - q * f + min(0, gain)
            assert realized % S == 0
            collected = min(free, max(0, int(-realized // S)))
            free -= collected
            forecast[owner, i] = (collected, Q(max(0, gain) + realized, S) + collected)
    return forecast


def run():
    rng = Random(704)
    base = setup()
    stats = Counter()
    for _ in range(64):
        w = deepcopy(base)
        versions = {k: 0 for k in w.accounts}
        rows = {k: (0, source(a)) for k, a in w.accounts.items()}

        def now():
            return {i: (m.price, m.index) for i, m in w.markets.items()}

        pinned = now()
        old = evaluate(rows, versions, pinned)
        assert evaluate(rows, versions, {1: pinned[1]}) is None
        assert evaluate({k: r for k, r in rows.items() if k != "long"}, versions, pinned) is None
        actions = [
            ([], ("mark", 0, rng.randint(82, 110) * S, rng.randint(-1, 1) * S)),
            ([], ("mark", 1, rng.randint(86, 92) * S, rng.choice([-2, -1, 1, 2]) * S)),
            ([], ("finalized_funding_epoch", 1, 1)),
            (["A"], ("deposit", "A", rng.randint(1, 4))),
            (["short"], ("withdraw", "short", 4)),
            (["shared"], ("checkpoint", "shared", 0)),
            (["buyer", "seller"], ("fill", "buyer", "seller", 1, -1, 90 * S, 2)),
        ]
        if rng.getrandbits(1):
            actions.insert(0, actions.pop())
        for dirty, op in actions:
            w.apply(*op)
            for k in dirty:
                versions[k] += 1
            if dirty:
                assert evaluate(rows, versions, now()) is None
                stats["refused_dirty"] += 1
                for k in dirty:
                    rows[k] = (versions[k], source(w.accounts[k]))
                    stats["rows_refreshed"] += 1
            assert evaluate(rows, versions, now()) is not None
            stats["actions"] += 1
        assert old != evaluate(rows, versions, now())
        assert evaluate(rows, versions, pinned) != evaluate(rows, versions, now())
        # Every release-ledger apply audits custody, signed lots and journals.
        before = deepcopy(vars(w))
        try:
            w.apply_atomic([("deposit", "short", 5), ("withdraw", "short", 1000)])
        except Rejected:
            assert before == vars(w)
            stats["rollback"] += 1
        else:
            raise AssertionError("over-withdrawal")
        w.apply("sweep", 1)
        preview = evaluate(rows, versions, now())
        # Independent release-style eager iteration over every account.
        names = list(w.accounts)
        rng.shuffle(names)
        for k in names:
            prior = w.accounts[k].cash
            pools = {i: m.pool for i, m in w.markets.items()}
            w.apply("collect", k)
            paid = 0
            for i, p in w.accounts[k].legs.items():
                want, claim = preview[k, i]
                assert (w.markets[i].pool - pools[i], Q(p.claim(w.markets[i]), S)) == (want, claim)
                paid += want
                stats["source_comparisons"] += 1
            assert w.accounts[k].cash + paid == prior
        m = w.markets[1]
        t = {k: claim for (k, i), (_, claim) in preview.items() if i == 1}
        assert {k for k, n in t.items() if n < 0} == {"A"}
        gap = -t["A"]
        draw = min(m.insurance_funded, m.insurance_limit, gap)
        assert 0 < draw < gap and sum(t.values()) == m.pool
        face = sum(max(0, x) for x in t.values())
        reserve = m.pool + draw
        awards = {k: reserve * x / face for k, x in t.items() if x > 0}
        assert sum(awards.values()) == reserve and face - reserve == gap - draw
        stats["reconciled"] += 1
    return stats


if __name__ == "__main__":
    print(json.dumps(run(), sort_keys=True, indent=2))
