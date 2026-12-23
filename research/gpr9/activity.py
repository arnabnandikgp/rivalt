"""Current-state solvency review versus a restarted fixed snapshot.

This module measures logical work. There is no SVM or scheduler model.
All input amounts are integral quote atoms, prices and indexes per whole lot.
"""

from copy import deepcopy
from fractions import Fraction
from random import Random

from live import Ledger


def pack(bank, keys):
    # W = B - c - u - J. Retain the exact side boundaries, including
    # rational keys. Flat cash or flat debt has no risk coordinate.
    sides = {1: [], -1: [], 0: []}
    for k in keys:
        p = bank.legs[k]
        w = p.lots * (p.entry - p.checkpoint) - bank.cash[k] - p.trading - p.funding
        assert int(w) == w
        sides[(p.lots > 0) - (p.lots < 0)].append((p.lots, int(w)))
    out = {}
    for sign, rows in sides.items():
        if not rows:
            continue
        if sign == 0:
            out[0] = sum(max(0, w) for _, w in rows)
        else:
            keys = [Fraction(w, q) for q, w in rows]
            out[sign] = (
                min(keys),
                max(keys),
                sum(q for q, _ in rows),
                sum(w for _, w in rows),
                rows,
            )
    return out


def evaluate(block, x):
    gap = reads = 0
    for sign, data in block.items():
        if not sign:
            gap += data
            continue
        low, high, qty, weight, rows = data
        if (sign == 1 and x >= high) or (sign == -1 and x <= low):
            continue
        if (sign == 1 and x <= low) or (sign == -1 and x >= high):
            gap += weight - qty * x
        else:
            reads += len(rows)
            gap += sum(max(0, w - q * x) for q, w in rows)
    return gap, reads


def activity(shards, seed):
    b = Ledger(shards, 0)
    b.old_payment()
    ids = list(b.cash)
    rng = Random(seed)
    blocks = [ids[i : i + 32] for i in range(0, len(ids), 32)]
    slot = {k: j for j, part in enumerate(blocks) for k in part}
    rev = [0] * len(blocks)
    saved = {}
    stale = reads = checks = writes = rebuilt = extra = 0
    cuts = 0

    def audit(dirty):
        nonlocal checks, reads, stale, writes, rebuilt, extra
        b.audit()
        for j in {slot[k] for k in dirty}:
            rev[j] += 1
            writes += 1
        gap = 0
        for j, keys in enumerate(blocks):
            if j in saved and saved[j][0] != rev[j]:
                stale += 1
            if j not in saved or saved[j][0] != rev[j]:
                saved[j] = (rev[j], pack(b, keys))
                rebuilt += len(keys)
            v, n = evaluate(saved[j][1], b.mark.price - b.mark.index)
            reads += n
            gap += v
        eager = b.bad()
        assert gap == sum(eager.values())
        extra += int(any(k not in original for k in eager))
        checks += 1
        return set(eager)

    original = set(b.bad())
    audit([])
    for step in range(80):
        # Every step starts a new market view. Compare a fresh review with
        # the record's source identities and a maintained position summary.
        b.mark.price = rng.choice([52, 55, 60, 65, 76, 88, 96, 130, 140])
        b.mark.index = rng.randrange(-3, 4)
        audit([])
        k = rng.randrange(1, b.n)
        amount = rng.randrange(1, 16)
        b.cash[k] += amount
        b.total += amount
        b.vault += amount
        audit([k])
        p = b.legs[k]
        equity = p.claim(b.mark)
        p.realize_funding(b.mark.index)
        assert p.claim(b.mark) == equity
        audit([k])
        # Matched exposure reduction between two unencumbered participants,
        # both comfortably above IM. No protected awards on these sources.
        if b.mark.price == 88 and b.legs["R"].lots > 1:
            for key, dq in (("R", -1), ("B", 1)):
                p = b.legs[key]
                prior = abs(p.lots)
                assert dq * p.lots < 0 and not b.history.get(key)
                p.fill(dq, 88, b.mark.index)
                assert abs(p.lots) == prior - 1
                assert b.cash[key] + min(0, p.claim(b.mark)) - 1 >= (88 * abs(p.lots) + 9) // 10
            b.cash["B"] -= 1
            b.fees += 1
            cuts += 1
            audit(["R", "B"])
        if step % 11 == 0:
            b = deepcopy(b)
            saved.clear()
            audit([])
    assert cuts and extra and stale and reads
    b.mark.price, b.mark.index = 96, 0
    assert not audit([])
    b.cross = 1
    assert not b.reconcile()
    b.cross = 0
    assert b.reconcile()
    return dict(
        checks=checks,
        block_updates=writes,
        invalidated=stale,
        rebuilt=rebuilt,
        member_fallbacks=reads,
        fresh_full_reads=checks * len(ids),
        added_debtor_checks=extra,
        reductions=cuts,
        cache_evictions=8,
    )


def scheduling(n, activity, writer):
    """One block review per turn. Exact version validation at publication.
    After the interactive prefix there is a quiet window of n turns.
    """
    # Compare identical source changes and the same terminal price.
    # A write must refresh its own summaries or invalidate that block.
    versions = [0] * n
    fixed = {}
    saved = {}
    fixed_done = current_done = None
    fixed_work = current_work = updates = 0
    for t in range(activity + n):
        if t < activity:
            fixed.clear()  # common price changed
            if writer != "mark":
                k = 0 if writer in ("hot", "hot_round_robin", "hot_eager") else (t * 13) % n
                versions[k] += 1
                if writer in ("eager", "hot_eager"):
                    saved[k] = versions[k]
                    updates += 1
                else:
                    saved.pop(k, None)
        for state in (fixed, saved):
            start = t % n if writer == "hot_round_robin" and state is saved else 0
            j = next(((i + start) % n for i in range(n) if (i + start) % n not in state), None)
            if j is not None:
                state[j] = versions[j]
                if state is fixed:
                    fixed_work += 1
                else:
                    current_work += 1
        if len(fixed) == n and fixed_done is None:
            assert [fixed[i] for i in range(n)] == versions
            fixed_done = t + 1
        if len(saved) == n and current_done is None:
            assert [saved[i] for i in range(n)] == versions
            current_done = t + 1
    assert fixed_done and current_done
    return dict(
        writer=writer,
        blocks=n,
        busy=activity,
        first_fixed=fixed_done,
        first_current=current_done,
        fixed_reads=fixed_work,
        current_reads=current_work,
        writer_updates=updates,
    )


def high_water():
    """A stale maximum can only postpone a proof. Clearing the last member
    allows the next arrival to start a new high-water history."""
    rng = Random(917)
    # All inputs and outputs are integer subatoms. This also exercises
    # rational keys within a single subatom of either endpoint.
    width = 20_500_000_000_000
    lo = 3 * width
    book = {}
    byte = delays = resets = 0
    for i in range(4096):
        if i % 53 == 52:
            book.clear()
            byte = 0
            resets += 1
            continue
        key = rng.randrange(12)
        if i % 7 == 0 and key in book:
            del book[key]
            if not book:
                byte = 0
        else:
            q = rng.randrange(1, 1001)
            r = rng.choice((0, 1, width * q - 1, rng.randrange(width * q)))
            w = lo * q + r
            book[key] = Fraction(w, q)
            byte = max(byte, 256 * (w - lo * q) // (q * width))
        if book:
            edge = lo + ((byte + 1) * width + 255) // 256
            maximum = max(book.values())
            assert 0 <= byte <= 255 and maximum < edge <= lo + width
            assert all(edge >= k for k in book.values())
            delays += int(edge - maximum > Fraction(width, 256) + 1)
    assert delays > 0 and resets > 0
    return dict(rounds=4096, clears=resets, looser_than_one_bucket=delays)
