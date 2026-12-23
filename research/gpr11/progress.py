"""Discrete service model. A batch authenticates up to ten positions, never a CU estimate."""

import json
from collections import deque
from copy import deepcopy
from bisect import bisect_right

SIZES = 500, 1500, 5000, 10000


class Review:
    def __init__(self, size, span):
        self.size = size
        self.span = span
        if span == "page":
            n = 3 * size // 4
            self.starts = [0, (n + 1) // 2, n, n + (size - n + 1) // 2, size]
        else:
            self.starts = list(range(0, size, span)) + [size]
        self.queue = deque(self.starts[:-1])
        self.left = {k: j - k for k, j in zip(self.starts, self.starts[1:])}
        self.read = 0
        self.rework = 0

    def dirty(self, row):
        i = bisect_right(self.starts, row)
        k = self.starts[i - 1]
        if k not in self.left:
            self.queue.append(k)
        length = self.starts[i] - k
        self.rework += length - self.left.get(k, 0)
        self.left[k] = length

    def serve(self):
        capacity = 10
        while capacity and self.queue:
            k = self.queue.popleft()
            n = min(capacity, self.left[k])
            self.read += n
            capacity -= n
            self.left[k] -= n
            if not self.left[k]:
                del self.left[k]
            else:
                self.queue.appendleft(k)


def simulate(size, scope, pattern):
    # Two balanced shards per side, three times as many longs as shorts.
    span = {"global": size, "page": "page", "block": 64, "row": 1}[scope]
    work = Review(size, span)
    rounds = size // 10
    stop = (12 if pattern == "below" else 4) * rounds
    writes = 0
    first = None
    restart = False
    # In reality GPR10 has no reset instruction. Global grants a free restart.
    for t in range(1, stop + rounds + 1):
        if t <= stop:
            if t % 7 == 0 and pattern in ("hot", "distributed"):
                row = 0 if pattern == "hot" else (writes * 137 + 3) % size
                work.dirty(row)
                writes += 1
            elif pattern in ("below", "saturated"):
                rate = 9 if pattern == "below" else 10
                for j in range(rate):
                    work.dirty(((t - 2) * 10 + j) % size)
                    writes += 1
        if t == rounds // 2:
            # A replacement keeper reconstructs only committed work.
            saved = deepcopy(work)
            work.serve()
            work = saved
            restart = True
        work.serve()
        if not work.queue:
            first = t
            break
    assert first and restart and work.read == size + work.rework and not work.left
    return dict(
        rows=size,
        scope=scope,
        trace=pattern,
        edits=writes,
        continuous=first if first <= stop else None,
        quiet_tail=max(0, first - stop),
        checks=work.read,
        discarded=work.rework,
    )


def run():
    records = [
        simulate(size, scope, pattern)
        for size in SIZES
        for pattern in ("mark_only", "hot", "distributed", "below", "saturated")
        for scope in ("global", "page", "block", "row")
    ]
    for r in records:
        if r["trace"] == "mark_only":
            assert r["continuous"] == r["rows"] // 10
        if r["trace"] == "hot":
            if r["scope"] == "row":
                assert r["continuous"] and not r["quiet_tail"]
            if r["scope"] in ("global", "page"):
                assert not r["continuous"]
        if r["trace"] == "below" and r["scope"] == "row":
            assert r["continuous"] and r["continuous"] <= r["rows"]
        if r["trace"] == "saturated":
            assert not r["continuous"]
    return records


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
