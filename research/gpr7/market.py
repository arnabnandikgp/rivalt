"""Joint host control. Exact rational projection, never an authorization to spend."""

from collections import Counter, defaultdict
from fractions import Fraction as Q
from pathlib import Path
import json
import sys

from book import Leg, Market

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr6"))
from workloads import positions, compare, stress  # noqa: E402
from partitions import Band, certify, barrier  # noqa: E402


def wallet(cash, reserve, triples, checks):
    """One owner, one real cash budget across three market IDs. Whole inputs."""
    original = equity = cash
    maintenance = 0
    wire = [cash, reserve]
    after, flows = [], []
    for q, entry, price, index in triples:
        wire.extend([q, entry, price, index])
        p = Leg()
        p.fill(q, entry, 0)
        m = Market(price, index=index)
        before = int(p.claim(m))
        equity += before
        maintenance += 500 * abs(q) * price
        p.prepare(m)
        amount = min(cash - reserve, max(0, -p.trading - p.funding))
        cash -= amount
        p.apply_subatoms(-amount)
        after.extend([amount, int(p.entry * q), q * p.checkpoint, p.trading, p.funding])
        assert p.claim(m) - amount == before
        flows.append((amount, int(p.claim(m))))
    assert original == cash + sum(a for a, _ in flows) and cash >= reserve
    checks[" ".join(map(str, wire))] = [cash, *after, equity, 10000 * equity - maintenance]
    return cash, flows


def portfolios(checks):
    # Peer prices and funding can change collection even in an unchanged market.
    distinct = set()
    count = 0
    for c in (60, 80, 150, 300):
        for r in (0, 10):
            for btc in (70, 100, 120, 140):
                for index in (-2, 0, 3):
                    for direction in (-1, 1):
                        for target in (70, 88, 120, 150):
                            legs = [
                                (direction, 120, btc, index),
                                (1, 120, target, 0),
                                (-1, 120, 135, 1),
                            ]
                            _, moves = wallet(c, r, legs, checks)
                            count += 1
                            if c == 60 and r == 0 and target == 70 and direction == 1:
                                distinct.add(moves[1][0])
    assert len(distinct) > 1 and count == len(checks)
    return dict(paths=count, eth_allocations=sorted(distinct))


def tick(q, w):
    return (2 * w) // (41 * q)


def refine(eligible, explicit, rows, p, f, ratio, expected, capacity):
    """Compare an ordered, fixed-entry / fixed-size leaf with whole ticks.
    For an ambiguous leaf, review every member, including nonmovers.
    Both projection and aggregation use rational math in this host test.
    """
    result = defaultdict(lambda: [0, 0, 0])

    def post(shard, side, dest, qty, w, cash):
        out = result[shard, side, dest]
        out[0] += qty
        out[1] += w
        out[2] += cash

    def ordered(ids):
        # A hypothetical maintained sorted run with prefix cash. Compare the
        # work of locating the split to the number of rows in an ambiguous leaf.
        nonlocal probes, splits
        q, e, _ = rows[ids[0]]
        pay = max(0, q * f, q * (e + f - p))
        shift = (q * (p - e - f) + pay) * (1 - ratio)

        def dest(j):
            nonlocal probes
            probes += 1
            return tick(q, q * e - rows[ids[j]][2] + shift)

        start = dest(0)
        end = dest(len(ids) - 1)
        prefix = [0]
        for i in ids:
            prefix.append(prefix[-1] + rows[i][2])
        boundary = len(ids)
        # With a common shift, the original half-open interval spans at
        # most two new ticks. Binary search locates the first different tick.
        if start != end:
            assert abs(end - start) == 1
            splits += 1
            lo, hi = 0, len(ids) - 1
            while hi - lo > 1:
                j = (lo + hi) // 2
                if dest(j) == start:
                    lo = j
                else:
                    hi = j
            boundary = hi
        for a, b, dest_id in [(0, boundary, start), (boundary, len(ids), end)]:
            if b > a:
                k = b - a
                assets = prefix[b] - prefix[a]
                post(
                    ids[0] % 2,
                    q > 0,
                    dest_id,
                    k * q,
                    k * (q * e + shift) - assets,
                    assets - k * pay,
                )

    def leaf(ids):
        nonlocal scanned, summaries, remapped
        q, e, _ = rows[ids[0]]
        k = len(ids)
        # This is the potential future summary. No stored individual entitlement.
        assets = sum(rows[i][2] for i in ids)
        pay = max(0, q * f, q * (e + f - p))
        face = q * (p - e - f) + pay
        shift = face * (1 - ratio)
        left, right = [tick(q, q * e - rows[i][2] + shift) for i in (ids[0], ids[-1])]
        if left != right:
            scanned += k
            for i in ids:
                leaf([i])
            return
        remapped += k * int(left != tick(q, q * e - rows[ids[0]][2]))
        post(ids[0] % 2, q > 0, left, k * q, k * (q * e + shift) - assets, assets - k * pay)

    probes = splits = summaries = scanned = remapped = 0
    for group in eligible:
        families = defaultdict(list)
        for i in group:
            families[rows[i][:2]].append(i)
        for ids in families.values():
            ids.sort(key=lambda i: rows[i][2])
            if capacity == 0:
                ordered(ids)
                summaries += 1
                continue
            for j in range(0, len(ids), capacity):
                summaries += 1
                leaf(ids[j : j + capacity])
    for i in explicit:
        if i and rows[i][0]:
            leaf([i])
    assert result == expected
    if capacity == 0:
        return dict(runs=summaries, endpoint_probes=probes, splits=splits)
    return dict(summaries=summaries, scanned=scanned, migrated=remapped)


def combine(wire, stats, spec, checks):
    """A paired cross book joins three control markets. Compare one slice here.
    The explicit paired flat claim and debt are already realized at entry.
    """
    _, _, p, f, side, _, _, _, _, _, _ = spec
    rows = positions(wire)
    n, mid = stats["traders"], ["BTC", "ETH", "SOL"].index(stats["market"])
    extra = [[], [], []]
    for vector in (1, -1):
        legs = [(vector * d, 120, p, f) for d in (1, -1, 1)]
        remaining, moves = wallet(300, 0, legs, checks)
        assert 20 * remaining > 3 * p and min(v for _, v in moves) >= 0
        for j, (q, _, _, _) in enumerate(legs):
            extra[j].append((q, *moves[j]))
    # Realized +4 and -4 are separate accounts. Only the latter pays.
    extra[mid].extend([(0, 4, 0), (0, 0, 4)])
    assert sum(q for q, _, _ in extra[mid]) == sum(x - a for _, a, x in extra[mid]) == 0
    band = Band(86, 92) if side == 1 else Band(148, 154)
    # Physical grouping here is analytical, deterministic round-robin shard.
    groups = defaultdict(list)
    explicit = []
    for i, (q, e, c) in enumerate(rows):
        if not q:
            explicit.append(i)
            continue
        groups[(i % 2, q > 0, tick(q, q * e - c))].append(i)
    eligible = []
    proofs = {}
    for indices in groups.values():
        block = [rows[i] for i in indices]
        j = len(proofs)
        proof = certify(j, block, band, 0) if all(0 < i < n for i in indices) else None
        if proof is None:
            explicit.extend(indices)
        else:
            proofs[j] = proof
            eligible.append(indices)
    blocks = [[rows[i] for i in ids] for ids in eligible]
    assert sorted(explicit + [i for block in eligible for i in block]) == list(range(len(rows)))
    parts = barrier(blocks, [0] * len(proofs), proofs, (p, f))
    assert parts
    _, _, net, collected, gross = parts
    gap = 0
    for i in explicit:
        q, e, c = rows[i]
        paid = min(c, max(0, q * f, q * (e - p + f)))
        net += q
        collected += paid
        left = q * (p - e - f) + paid
        gap += max(0, -left)
        gross += max(0, left)
    assert (net, collected, gross, gap) == (0, stats["paid_in"], stats["gross"], stats["gap"])
    for q, a, x in extra[mid]:
        gross += x
        collected += a
    draw = stats["available_draw"]
    budget = collected + draw
    ratio = Q(budget, gross)
    assert 0 < ratio < 1
    # Eager path, by source. Reconstruct the exact post-event key and cash,
    # including the new funding checkpoint. Test both directions of movement.
    observed = paid_total = principal = loss = locked = 0
    moved = set()
    cell_after = defaultdict(lambda: [0, 0, 0])
    for i, (q, e, c) in enumerate(rows):
        a = Leg()
        if q:
            a.fill(q, e, 0)
        m = Market(p, index=f)
        a.prepare(m)
        paid = min(c, max(0, -a.trading - a.funding))
        a.apply_subatoms(-paid)
        principal += c - paid
        paid_total += paid
        face = int(a.claim(m))
        if not i:
            assert face == -gap and c == paid
            continue
        assert face >= 0
        award = ratio * face
        loss += face - award
        observed += award
        if not q:
            continue
        locked += award
        old = q * e - c
        w = q * (p - f) - (c - paid) - award
        assert w == old + face - award
        assert 20 * ((c - paid) + award) > abs(q) * p
        if tick(q, w) != tick(q, old):
            moved.add(i)
        a.entry = Q(p)
        a.checkpoint = f
        a.trading = award
        a.funding = 0
        for price, idx in ((p, f), (p + 3, f - 1), (p - 4, f + 1)):
            assert c - paid + a.claim(Market(price, index=idx)) == q * (price - idx) - w
        key = (i % 2, q > 0, tick(q, w))
        cell = cell_after[key]
        cell[0] += q
        cell[1] += w
        cell[2] += c - paid
    assert sum(v[0] for v in cell_after.values()) + rows[0][0] == 0
    assert principal + paid_total == sum(c for _, _, c in rows)
    for q, a, x in extra[mid]:
        paid_total += a
        observed += x * ratio
        loss += x * (1 - ratio)
        if q:
            locked += x * ratio
    assert paid_total + draw == observed == budget
    assert observed - budget + draw - gap + loss == 0
    # Rival upper bound only. Summaries do not prove no rekey. This
    # retrospective oracle counts rows if entire cells stayed in place.
    affected = sum(len(g) for g in eligible if moved.intersection(g))
    eligible_count = sum(map(len, eligible))
    # Count only the separate continuing live records. The borrower and receiver
    # are fixed accounts. Omit even the remaining page, fee and wallet inputs.
    exceptions = sum(i != 0 and rows[i][0] != 0 for i in explicit)
    need = exceptions + affected
    leaves = {str(b): refine(eligible, explicit, rows, p, f, ratio, cell_after, b) for b in (8, 32)}
    assert all(v["migrated"] == len(moved) for v in leaves.values())
    ordered = refine(eligible, explicit, rows, p, f, ratio, cell_after, 0)
    return dict(
        ordered=ordered,
        population=stats["population"],
        market=stats["market"],
        scenario=stats["scenario"],
        traders=n,
        makers=stats["makers"],
        groups=len(proofs),
        candidates=eligible_count,
        changed=len(moved),
        affected=affected,
        explicit=len(explicit),
        wide=2 * need > 64,
        leaves=leaves,
        exceptions=exceptions,
        draw=draw,
        gap=gap,
        gross=gross,
        reserve=budget,
        locked=str(locked),
        grouped_stable=eligible_count - affected,
        post_cells=len(cell_after),
    )


def matrix():
    rust, checks = {}, {}
    result = portfolios(checks)
    samples = []
    counts = Counter()
    for total, lanes in [(500, 8), (1500, 8), (5000, 16), (10000, 32)]:
        for mid in range(3):
            n = total // 3 + int(mid < total % 3)
            for spec in stress.scenarios():
                wire, answer, stats = stress.book(3 * n, mid, lanes, spec)
                rust[wire] = answer
                counts[stats["release"]] += 1
                if stats["release"] == "pending":
                    stats["population"] = total
                    samples.append(combine(wire, stats, spec, checks))
    compare("gpr5-control", rust)
    compare("gpr7-wallet", checks)
    return dict(
        controls=len(rust),
        remedies=counts,
        wallets=result,
        unique_wallets=len(checks),
        mixed=samples,
    )


if __name__ == "__main__":
    print(json.dumps(matrix(), sort_keys=True, indent=2))
