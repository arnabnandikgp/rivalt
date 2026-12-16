"""Independent decoding and inclusive predecessor/successor probes on signed bank snapshots."""
from base64 import b64decode
from bisect import bisect_left, bisect_right
from hashlib import sha256
from random import Random
from struct import unpack_from

BIAS = 1 << 63
DISCRIMINATOR = sha256(b"account:RiskDirectory").digest()[:8]


def bounds(keys, x, reverse):
    i = bisect_right(keys, x) - 1 if reverse else bisect_left(keys, x)
    return keys[i] if 0 <= i < len(keys) else None


def unpack_pages(words):
    return sorted((key << 6) + bit - BIAS for key, mask in words.items()
                  for bit in range(64) if mask >> bit & 1)


def select(mask, digit, reverse):
    valid = mask & ((2 << digit) - 1) if reverse else mask & -(1 << digit)
    if not valid:
        return None
    return valid.bit_length() - 1 if reverse else (valid & -valid).bit_length() - 1


def decode(mode, entries, side="long", shard=0):
    """Return directory size, allocated pages and a native-layout host search function."""
    buf = {}
    for e in entries:
        b = b64decode(e["data"])
        assert b[:8] == DISCRIMINATOR
        version, bump, market, s, group, level, prefix, value = unpack_from("<BBIBHBQQ", b, 8)
        assert (version, market, s, group) == (7, 0, int(side == "short"), shard)
        assert (level, prefix) == (e["level"], int(e["prefix"]))
        assert (level, prefix) not in buf
        buf[level, prefix] = b
    size = sum(map(len, buf.values()))
    if mode in ("sdk", "radix"):
        nodes = {k: unpack_from("<Q", b, 26)[0] for k, b in buf.items()}
        assert size == 34 * len(buf)
        assert nodes[10, 0] < (1 << 16)
        for (level, prefix), mask in nodes.items():
            assert 0 <= level <= 10 and mask
            if level < 10:
                assert nodes[level + 1, prefix >> 6] >> (prefix & 63) & 1
            if level:
                for bit in range(64):
                    if mask >> bit & 1:
                        assert (level - 1, prefix * 64 + bit) in nodes
        words = {p: m for (l, p), m in nodes.items() if l == 0}

        def search(x, reverse):
            biased = x + BIAS
            probes = 0

            def descend(level, prefix, tight):
                nonlocal probes
                probes += 1
                mask = nodes[level, prefix]
                digit = (biased >> (level * 6)) & 63 if tight else (63 if reverse else 0)
                while (bit := select(mask, digit, reverse)) is not None:
                    child = prefix * 64 + bit
                    if level == 0:
                        return child - BIAS
                    found = descend(level - 1, child, tight and bit == digit)
                    if found is not None:
                        return found
                    mask ^= 1 << bit
                return None

            result = descend(10, 0, True)
            return result, probes, probes
    else:
        assert len(buf) == 1
        b = buf[10, 0]
        count, = unpack_from("<Q", b, 26)
        assert 1 <= count <= 64
        if mode == "tree":
            assert len(b) == 2120
            root, = unpack_from("<I", b, 40)
            assert unpack_from("<Q", b, 56)[0] == count
            nodes = {i: unpack_from("<IIIIQQ", b, 72 + (i-1)*32) for i in range(1, count+1)}
            visited = set()

            def check(i, parent, lo, hi, red):
                if not i:
                    return 1
                assert i not in visited
                visited.add(i)
                left, right, up, color, word, mask = nodes[i]
                assert lo < word < hi and up == parent and mask and color in (0, 1)
                assert not (red and color)
                left_height = check(left, i, lo, word, color)
                assert left_height == check(right, i, word, hi, color)
                return left_height + (color == 0)

            check(root, 0, -1, 1 << 58, True)
            assert len(visited) == count
            words = {row[4]: row[5] for row in nodes.values()}

            def find(key, reverse):
                i, best, steps = root, None, 0
                while i:
                    left, right, _, _, k, _ = nodes[i]
                    steps += 1
                    if k == key:
                        return k, steps
                    if (k < key) == reverse:
                        best = k
                    i = left if key < k else right
                return best, steps
        else:
            assert mode == "sorted" and len(b) == 1064
            rows = [unpack_from("<QQ", b, 40 + i*16) for i in range(count)]
            words = dict(rows)
            assert len(words) == count and list(words) == sorted(words) and all(words.values())
            assert all(k < 1 << 58 for k in words)

            def find(key, reverse):
                lo, hi, steps = 0, count, 0
                while lo < hi:
                    mid = (lo + hi) // 2
                    steps += 1
                    if rows[mid][0] < key or (reverse and rows[mid][0] == key):
                        lo = mid + 1
                    else:
                        hi = mid
                pos = lo - int(reverse)
                return rows[pos][0] if 0 <= pos < count else None, steps

        def search(x, reverse):
            prefix, digit = divmod(x + BIAS, 64)
            candidate, probes = find(prefix, reverse)
            if candidate == prefix:
                bit = select(words[prefix], digit, reverse)
                if bit is not None:
                    return prefix * 64 + bit - BIAS, probes, 1
                candidate, extra = find(prefix + (-1 if reverse else 1), reverse)
                probes += extra
            if candidate is None:
                return None, probes, 1
            bit = select(words[candidate], 63 if reverse else 0, reverse)
            return candidate * 64 + bit - BIAS, probes, 1

    return size, unpack_pages(words), search


def verify(mode, snapshot):
    size, pages, search = decode(mode, snapshot["entries"])
    expected = sorted(map(int, snapshot["indices"]))
    assert pages == expected
    rng = Random(42)
    queries = {x + d for x in pages for d in (-1, 0, 1) if -BIAS <= x + d < BIAS}
    queries.update([-BIAS, -65, -64, -1, 0, 1, 63, 64, BIAS - 1])
    for radius in (BIAS, 1 << 17):
        queries.update(rng.randrange(-radius, radius) for _ in range(1000))
    work, reads = [], []
    for x in queries:
        for rev in (True, False):
            observed, visits, accounts = search(x, rev)
            assert observed == bounds(expected, x, rev)
            work.append(visits)
            reads.append(accounts)
    return dict(pages=len(pages), directory_bytes=size, accounts=len(snapshot["entries"]),
                rent=sum(e["lamports"] for e in snapshot["entries"]), probes=len(work),
                worst_nodes=max(work), worst_accounts=max(reads))
