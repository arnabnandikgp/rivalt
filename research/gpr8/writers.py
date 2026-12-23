"""Host-only mutable blocks. Exercise actual recomputation and stale versions.
Amounts in quarter atoms. A short q=-1 from e with c cash has K=e+c.
A quarter haircut at the 88 cut gives 4K'=4K-(e-88).
"""

from collections import Counter
from random import Random


def run():
    rows = [(120 + (i % 5), 28 + (i % 7)) for i in range(512)]
    out = []
    for size in (1, 4, 16, 64, 512):
        book = rows.copy()
        rng = Random(812)
        versions = [0] * (len(rows) // size)

        def block(j):
            return book[j * size : (j + 1) * size]

        def summarize(j):
            keys = [4 * (e + c) for e, c in block(j)]
            shifts = [88 - e for e, c in block(j)]
            return (min(keys) + min(shifts), max(keys) + max(shifts), sum(keys) + sum(shifts))

        blocks = [summarize(j) for j in range(len(versions))]
        reads = changed = stale = 0

        def check(stamp):
            nonlocal reads, stale
            if stamp != versions:
                stale += 1
                return
            result = Counter()
            for j, (lo, hi, w) in enumerate(blocks):
                if lo // 82 == hi // 82:
                    result[lo // 82] += w
                else:
                    reads += size
                    for e, c in block(j):
                        x = 4 * (88 + c) + 3 * (e - 88)
                        result[x // 82] += x
            eager = Counter()
            for e, c in book:
                x = 3 * e + 4 * c + 88
                eager[x // 82] += x
            assert result == eager

        for step in range(1024):
            prior = versions.copy()
            i = rng.randrange(len(rows))
            j = i // size
            e, c = book[i]
            # Point edits within the same source tick. Some edit pairs
            # restore the exact old envelope but must still invalidate it.
            book[i] = (e, c + 1 if c <= 32 else c - 1)
            versions[j] += 1
            after = summarize(j)
            changed += int(blocks[j] != after)
            blocks[j] = after
            if step % 8 == 0:
                book[i] = (e, c)
                versions[j] += 1
                blocks[j] = summarize(j)
                assert blocks[j] == summarize(j)
            check(prior)
            check(versions.copy())
        assert stale == 1024
        out.append(
            dict(
                size=size,
                summaries=len(blocks),
                refreshed_members=size * sum(versions),
                stale_refusals=stale,
                changed=changed,
                extra_rows=reads,
            )
        )
    return out
