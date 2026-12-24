"""Service experiment. Work units are authenticated position reads, never CU."""

from copy import deepcopy
from math import ceil
from books import SIZES
from progress import Review


def stress(size, count, policy, trace):
    # Membership is fixed here. A review can be committed atomically with
    # its last batch. A separately submitted seal is modeled below.
    if count == 0:
        return dict(turns=0, invalidated=0, writer=0, quiet=0, lost=0)
    span = dict(global_scan=count, page=max(1, ceil(count / 4)), row=1, eager=1)[policy]
    work = Review(count, span)
    period = max(2, ceil(count / 10))
    stop = period * 12
    edits = lost = 0
    for turn in range(1, stop + period + 2):
        if turn <= stop:
            indices = []
            if trace == "hot" and turn % 3 == 0:
                indices = [0]
            if trace == "distributed" and turn % 3 == 0:
                indices = [(edits * 137 + 3) % count]
            if trace in ("nine", "ten", "missed"):
                width = 10 if trace == "ten" else 9
                indices = [
                    ((turn - 2) * 10 + j) % count for j in range(min(width, count))
                ]
            for k in indices:
                edits += 1
                if policy != "eager":
                    work.dirty(k)
            if trace == "missed" and turn % 8 == 0:
                lost += 1
                continue
        if turn == max(1, period // 2):
            # Crash after building one page. Only committed work survives.
            staged = deepcopy(work)
            staged.serve()
            assert staged.read > work.read
        work.serve()
        if not work.queue:
            assert work.read == count + work.rework
            return dict(
                turns=turn if turn <= stop else None,
                quiet=max(0, turn - stop),
                invalidated=work.rework,
                writer=edits if policy == "eager" else 0,
                lost=lost,
            )
    raise AssertionError((size, count, policy, trace))


def versions():
    # Ordered exact registry. State is (nonce, cash, held, lots, fee).
    registry = [(0, 200, 7, 3, 0) for _ in range(30)]
    cache = dict(enumerate(registry))
    dirty = set()
    rejected = 0

    def write(i, held, q=3, fee=0):
        seq, cash, _, _, paid = registry[i]
        registry[i] = (seq + 1, cash - fee, held, q, paid + fee)
        dirty.add(i)
        assert cache[i] != registry[i] and cash - fee >= held

    def accept(i, receipt):
        if receipt[0] != registry[i][0]:
            return False
        cache[i] = receipt
        dirty.discard(i)
        return True

    for i in range(30):
        initial = cache[i]
        write(i, 30)
        pending = registry[i]
        write(i, 10)
        write(i, 7)
        assert registry[i][1:] == initial[1:]
        for receipt in (initial, pending):
            assert not accept(i, receipt)
            rejected += 1
        assert accept(i, registry[i])
        write(i, 10)
        write(i, 9, 2, 1)
        assert accept(i, registry[i])
        write(i, 7, 2)
        assert dirty == {i}
        assert accept(i, registry[i])
        assert not dirty and list(cache.values()) == registry
        assert sum(r[1] + r[-1] for r in registry) == 30 * 200
    # One new mutation each time a separately prepared seal is sent.
    for j in range(100):
        i = j % 30
        stamp = registry[i][0]
        write(i, 7 + (j // 30 + 1) % 2, 2)
        assert dirty and stamp != registry[i][0]
        assert accept(i, registry[i]) and not dirty
    return dict(stale_receipts=rejected, separate_seal_misses=100)


def owners():
    # Non-additivity under partial releases and owner splits, in internal units.
    # Each of two scopes has unit face in a 3-face book with 2 reserved.
    # A pre-existing credit and an unrelated isolated debt are separate.
    numerator, denominator = 2, 3

    def floor(n):
        return n * numerator // denominator

    assert floor(2) == 1 and 2 * floor(1) == 0
    for order in [(0, 1), (1, 0)]:
        cleared = 0
        for k in order:
            cleared += 1
            assert floor(cleared) == int(cleared == 2)
    # No assumption that an owner award permits a cross-scope transfer.
    old = 5
    assert old + floor(2) == 6 and old + floor(1) == 5
    # With 10 shared cash and two simultaneous 8 debits, a per-leg
    # calculation would spend 16 and conceal a 6-unit shortfall.
    cash, losses = 10, [8, 8]
    assert sum(min(x, cash) for x in losses) == 16 and sum(losses) - cash == 6
    # Enumerate all live integer cut prices admissible for the signed shape.
    carry = {}
    for size in SIZES:
        n = 3 * size // 4
        lots = 2 * n + 2
        # Count arithmetic mismatches only, independent of eligibility.
        carry[size] = sum(
            2 * ((53 * n - 1 + 88 - p) * 10**12 % lots) >= lots for p in range(1, 58)
        )
    return dict(
        one_cleared=floor(1),
        both_cleared=floor(2),
        joint_gap=6,
        paired_floor_mismatch=carry,
    )


def run():
    traces = ["quiet", "hot", "distributed", "nine", "ten", "missed"]
    policies = ["global_scan", "page", "row", "eager"]
    rows = []
    for n in SIZES:
        for k in (0, 1, n // 100, n // 20, n // 4, n):
            for policy in policies:
                for trace in traces:
                    result = stress(n, k, policy, trace)
                    rows.append(
                        dict(size=n, exceptions=k, policy=policy, trace=trace, **result)
                    )
                    if (
                        policy == "eager"
                        or trace == "quiet"
                        or (policy == "row" and trace not in ("ten", "missed"))
                    ):
                        assert result["turns"] is not None
    assert len(rows) == 576
    return dict(versions=versions(), owners=owners(), samples=rows)


if __name__ == "__main__":
    import json

    print(json.dumps(run(), sort_keys=True, indent=2))
