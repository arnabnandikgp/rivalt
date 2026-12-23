"""Mixed financial edits and post-seal owner arithmetic. No claim of general SVM support."""

from collections import defaultdict
from copy import deepcopy
from fractions import Fraction
import json
from pathlib import Path
from random import Random
import sys
from index import Block, Row, book, independent

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr9"))
from live import Ledger  # noqa: E402

U = 10**12


def active(size):
    """Eager P01 positions vs refreshed 64-row blocks on a GPR9 book."""
    x = Ledger([i % 2 for i in range(size)], 0)
    keys = list(x.cash)
    dirty = {k: i // 64 for i, k in enumerate(keys)}
    groups = [keys[j : j + 64] for j in range(0, len(keys), 64)]
    blocks = {}
    rng = Random(size + 11)
    stats = defaultdict(int)

    def row(k):
        leg = x.legs[k]
        basis = leg.entry * leg.lots - leg.trading + x.history.get(k, 0)
        fields = (leg.lots, int(basis), leg.lots * leg.checkpoint + leg.funding, x.cash[k])
        assert all(n == int(n) for n in fields)
        return Row(k, *map(int, fields))

    def check(changed):
        x.audit()
        for i in {dirty[k] for k in changed}:
            blocks[i] = Block([row(k) for k in groups[i]])
            stats["rebuilt_rows"] += len(groups[i])
        g, d, _ = map(
            sum, zip(*(block.query(x.mark.price, x.mark.index) for block in blocks.values()))
        )
        gross = deficit = resources = 0
        for k, leg in x.legs.items():
            due = max(0, -leg.pending(x.mark.index) - leg.funding)
            first = min(x.cash[k], due)
            face = leg.claim(x.mark) - x.history.get(k, 0) + first
            actual = min(x.cash[k] - first, max(-face, 0))
            gross += max(face, 0)
            deficit += max(-face - actual, 0)
            resources += first + actual
        assert (g, d, g - d) == (gross, deficit, resources)
        stats["checks"] += 1
        stats["positive_gap"] += int(d > 0)
        return g, d

    check(keys)
    x.old_payment()
    check(["C"])
    stale = check([])
    x.mark.price = 96
    live = check([])
    assert stale[1] > 0 and live[1] == 0
    # A cash release to free margin is an internal transfer, outside the active book.
    # Here use an actual deposit instead so the existing reference can audit its vault.
    for t in range(36):
        x.mark.price = rng.choice([50, 55, 62, 76, 87, 91, 104, 140]) if t % 6 else 88
        x.mark.index = rng.randrange(-3, 4)
        check([])
        k = 0 if t % 2 else rng.randrange(1, x.n)
        x.vault += 1
        x.total += 1
        x.cash[k] += 1
        check([k])
        face = x.legs[k].claim(x.mark)
        x.legs[k].realize_funding(x.mark.index)
        assert x.legs[k].claim(x.mark) == face
        check([k])
        if t % 6 == 0:
            for key, dq in (("B", 1), ("R", -1)):
                p = x.legs[key]
                assert p.lots * dq < 0 and not x.history.get(key)
                p.fill(dq, 88, x.mark.index)
                assert x.cash[key] - 1 + min(0, p.claim(x.mark)) >= (88 * abs(p.lots) + 9) // 10
            x.cash["B"] -= 1
            x.fees += 1
            stats["reductions"] += 1
            check(["B", "R"])
        if t % 11 == 0:
            before = check([])
            x = deepcopy(x)
            blocks.clear()
            assert check(keys) == before
            stats["restarts"] += 1
    assert x.hold and x.old == 24 * (size // 4)
    return dict(rows=size, stale_gap=stale[1], recovered_gap=live[1], **stats)


def frozen(size):
    # Three already resolved, separately backed generations. This is the financial
    # allocation layer only. No exposure decision follows from the positive sum.
    rows = book(size)
    rng = Random(900 + size)
    queue = []
    reserve = {}
    oracle = {}
    count = {}
    for epoch, (price, funding) in enumerate(((75, -4), (121, 6), (90, 1))):
        gross, gap, pool, owners = independent(rows, price, funding)
        assert Block(rows).query(price, funding)[:2] == (gross, gap)
        reserve[epoch] = pool * U
        count[epoch] = sum(1 for x in owners.values() if x)
        for owner, face in owners.items():
            if face:
                oracle[epoch, owner] = int(Fraction(face, gross) * pool * U)
        for j, r in enumerate(rows):
            # Piecewise affine expression, independent of the eager payment loop.
            y = r.q * price - r.basis
            z = r.checkpoint - r.q * funding
            value = max(0, y + max(z, min(0, z + r.cash)))
            if value:
                queue.append((epoch, j, r.owner, value * pool * U, gross, j % 3))
    expected = {e: reserve[e] - sum(x for (g, o), x in oracle.items() if g == e) for e in reserve}

    def materialize(order):
        sums = defaultdict(int)
        assigned = defaultdict(int)
        released = defaultdict(int)
        cleared = defaultdict(int)
        seen = set()
        pots = reserve.copy()
        for i, (e, j, o, n, d, lock) in enumerate(order):
            if (e, j) in seen:
                continue
            seen.add((e, j))
            # Rights can only increase from previously unseen positive scopes.
            # A floor for the owner is taken on the accumulated numerator.
            key = e, o
            sums[key] += n
            delta = sums[key] // d - assigned[key]
            assert 0 <= delta <= pots[e]
            pots[e] -= delta
            assigned[key] += delta
            if lock != 2:
                cleared[key] += n
            unlocked = cleared[key] // d
            assert released[key] <= unlocked <= assigned[key]
            released[key] = unlocked
            if i == len(order) // 3:
                seen = deepcopy(seen)
                pots = deepcopy(pots)
        assert dict(assigned) == oracle and pots == expected and len(seen) == len(queue)
        assert all(0 <= pots[e] < count[e] for e in pots)
        # Only here is any remainder eligible for dust disposition.
        return dict(released), sum(pots.values())

    forward = materialize(queue)
    rng.shuffle(queue)
    assert materialize(queue + queue[:127]) == forward
    assert materialize(list(reversed(queue))) == forward
    return dict(
        rows=size,
        generations=3,
        positive_scopes=len(queue),
        owner_awards=len(oracle),
        dust_units=forward[1],
        locked_units=sum(oracle.values()) - sum(forward[0].values()),
    )


def run():
    return dict(
        live=[active(n) for n in (500, 1500)], frozen=[frozen(n) for n in (500, 1500, 5000, 10000)]
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
