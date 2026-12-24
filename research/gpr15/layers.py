"""Random-order deferred reads and retirement against immediate average-entry updates."""

from collections import Counter
from random import Random
import json
from reconcile import U, M, fixture, apply, Market, initial, stairs


def record(s):
    x = s.leg
    return (
        x.lots,
        x.lots * x.entry,
        x.trading,
        x.funding + x.lots * x.checkpoint,
        s.cash,
        s.rights,
        s.locked,
        s.owner,
        s.kind,
    )


def evaluate(row, p, f):
    q, b, t, h, c, *tail = row
    d = q * f - h
    fc = min(c, max(d, 0))
    y = q * p - b + t - d + fc
    take = fc + min(c - fc, max(-y, 0))
    insolvent = y + take - fc < 0
    eligible = (
        tail[-1] in (0, 4) and q * p >= b and 20 * (c + q * p - b + t - d) > abs(q) * p
    )
    return take, max(0, y), insolvent, eligible


def transform(group, cut):
    p, f, g, budget, older, need = cut
    output = []
    faces = Counter()
    cleared = Counter()
    open_lots = Counter()
    ahead = list(older)
    for row in group:
        q, _, _, _, c, old, locked, owner, kind = row
        debit, gain, lost, eligible = evaluate(row, p, f)
        i = int(q < 0)
        closed = abs(q) if lost else 0
        if eligible and not lost:
            closed = min(abs(q), max(0, need[i] - ahead[i]))
            ahead[i] += abs(q)
        keep = abs(q) - closed
        new = keep if q >= 0 else -keep
        output.append([new, p * new, 0, f * new, c - debit, old, locked, owner, kind])
        faces[owner] += gain
        cleared[owner] += gain * closed // abs(q) if q else gain
        open_lots[owner] += keep
    for owner, face in faces.items():
        x = output[owner % 4]
        assert x[7] == owner
        a = face * budget // g
        x[5] += a
        x[6] = a - cleared[owner] * budget // g + (x[6] if open_lots[owner] else 0)
    return [tuple(r) for r in output]


def run(n, window):
    rows = initial(n, 0, "stair") if window else fixture(n)
    if window:
        for k in range(n // 2):
            rows[k * 2].cash = (
                12000 if k % 32 == 0 else 100000 - stairs()[k % 32] - 20
            ) * M
    marks = (
        [(p * M, 0, U) for p in stairs()]
        if window
        else [(70 * U, U, 2 * U), (24 * U, -U // 2, 3 * U)]
    )
    physical = [list(map(record, rows[i : i + 4])) for i in range(0, n, 4)]
    age = [0] * (n // 4)
    ring = {}
    allowance = 7 * U
    reads = Counter()
    retired = 0
    rng = Random(151500 + n)

    def view(j, end):
        x = physical[j]
        for k in range(age[j] + 1, end + 1):
            x = transform(x, ring[k][j])
        return x

    def advance(j, end):
        physical[j] = view(j, end)
        age[j] = end

    for e, (p, f, peer) in enumerate(marks, 1):
        if e > 4:
            for j in range(len(age)):
                if age[j] < e - 4:
                    advance(j, e - 4)
            assert min(age) >= e - 4
            del ring[e - 4]
            retired += 1
        # Compute eligible prefixes from virtual reads. Reference pairs borrowers individually.
        offered = [0, 0]
        need = [0, 0]
        prefixes = []
        for j in range(len(age)):
            prefixes.append(tuple(offered))
            for x in view(j, e - 1):
                _, _, lost, eligible = evaluate(x, p, f)
                side = int(x[0] < 0)
                if lost:
                    need[1 - side] += abs(x[0])
                elif eligible:
                    offered[side] += abs(x[0])
        target = apply(rows, Market(p, index=f), peer, allowance)
        allowance -= target["draw"]
        assert need == [target["need_short"], target["need_long"]]
        ring[e] = [
            (p, f, target["gross"], target["budget"], prev, need) for prev in prefixes
        ]
        ids = list(range(n // 4))
        rng.shuffle(ids)
        for j in ids:
            if j and rng.randrange(3) == 0:
                advance(j, e)
            current = view(j, e)
            reads[e - age[j]] += 4
            assert current == list(map(record, rows[j * 4 : j * 4 + 4]))
            assert view(j, e) == current
    for j in range(n // 4):
        advance(j, len(marks))
    assert [x for block in physical for x in block] == list(map(record, rows))
    return dict(n=n, cuts=len(marks), retired=retired, reads_by_depth=reads)


if __name__ == "__main__":
    print(json.dumps([run(500, True), run(10000, False)], indent=2))
