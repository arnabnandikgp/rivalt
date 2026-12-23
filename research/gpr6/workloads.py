"""GPR6 host comparison. All amounts are whole quote atoms unless rational.
Keep collection history explicit. A sweep is an economic event, not a dry run.
"""
from collections import Counter, defaultdict
from fractions import Fraction as Q
from pathlib import Path
import json
import subprocess
import sys

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "gpr5"))
import stress  # noqa: E402

BIN = here.parents[1] / "target/controls/debug"


def compare(binary, cases):
    lines = subprocess.run([BIN/binary], check=True, text=True, stdout=subprocess.PIPE,
                           input="".join(key+"\n" for key in cases)).stdout.splitlines()
    assert len(lines) == len(cases)
    for (key, expected), line in zip(cases.items(), lines):
        assert list(map(int, line.split())) == expected, (key, line, expected)


def positions(wire):
    n, lanes, *rest = map(int, wire.split())
    makers = [[0, None, 0] for _ in range(lanes)]
    rows = []
    data = rest[7:]
    assert len(data) == 4*n
    for i in range(0, len(data), 4):
        lane, q, entry, c = data[i:i+4]
        rows.append((q, entry, c))
        m = makers[lane]
        assert m[1] in (None, entry)  # every trade on each lane has one price
        m[0] -= q
        m[1] = entry
        m[2] += 80*abs(q)
    rows.extend((q, e or 120, c) for q, e, c in makers)
    assert sum(q for q, _, _ in rows) == sum(q*e for q, e, _ in rows) == 0
    return rows


def history(row, sequence, checks, reserve=0):
    """Independent basis + net debt ledger. Compare each distinct input with Rust."""
    q, entry, initial = row
    key = " ".join(map(str, (*row, reserve, *(x for snap in sequence for x in snap))))
    if key in checks:
        return checks[key]
    cash, pool, basis, checkpoint, realized, funding = initial, 0, q*entry, 0, 0, 0
    for p, index in sequence:
        funding += checkpoint-q*index
        checkpoint = q*index
        new_basis = min(basis, q*p)  # signed, including shorts
        realized += new_basis-basis
        basis = new_basis
        net = realized+funding
        transfer = min(cash-reserve, max(0, -net))
        cash -= transfer
        pool += transfer
        left = net+transfer
        if left >= 0:  # all realized trading in this workload comes from losses
            realized, funding = 0, left
        elif funding >= 0:
            realized, funding = left, 0
        else:
            realized = min(0, realized+transfer)
            funding = left-realized
        assert cash >= reserve and cash+pool == initial
        assert q == 0 or q*entry-initial == basis-realized-funding-checkpoint-cash
        assert q*p-basis+realized+funding == q*(p-index-entry)+pool
    checks[key] = [cash, pool, basis, checkpoint, realized, funding]
    return checks[key]


def sweep(rows, spec, rec, checks):
    """Only sweep ordinary live sources. Resolve the borrower at the last mark.
    Compare four schedules from the same entries, with the same final mark/index.
    """
    _, prior, mark, index, side, *_ = spec
    last = (mark, index)
    draw = rec["available_draw"]
    cut = rec["impairment"]
    result = {}
    for label in ("direct", "stable", "moving", "overshoot", "rolling"):
        early = residual = repeated = writes = revisits = 0
        signed = assets = gross = 0
        for i, row in enumerate(rows):
            q, entry, original = row
            first = last
            if label == "moving":
                first = (prior, index)
            if label == "overshoot":
                first = (mark-4*side, index)
            if label == "rolling":
                # Eight consecutive chunks ending at the new coordinate.
                first = (mark+side*(7-i%8), 0)
            pre = ()
            paid = 0
            if i and label != "direct" and q:
                pre = (first,)
                paid = history(row, pre, checks)[1]
                early += paid
                writes += int(paid > 0)
            cash, pool, basis, _, trading, funding = history(row, pre+(last,), checks)
            claim = q*mark-basis+trading+funding
            if label in ("moving", "stable"):
                # Require equal per-owner cash and claims, even if different
                # histories could by chance leave the total face unchanged.
                assert [cash,pool,basis,q*index,trading,funding] == history(row, (last,), checks)
            assert claim == q*(mark-entry-index)+pool
            signed += claim
            assets += cash
            gross += max(0, claim)
            assert min(0, claim) == (0 if i else -rec["gap"])
            if i:
                revisits += int(pool > paid)
                repeated += int(pool > paid > 0)
                residual += pool-paid
                assert 20*(cash+claim) > abs(q)*mark
            else:
                debtor = pool
        backing = early+residual+debtor
        assert signed == backing == gross-rec["gap"]
        assert assets+backing == sum(c for _, _, c in rows)
        # Under the GPR counterfactual only. Insurance, write-off, impairment.
        assert (gross-cut)-(backing+draw) + (draw-rec["gap"]+cut) == 0
        if label in ("direct", "moving", "stable"):
            assert gross == rec["gross"]
        result[label] = dict(previous_debits=writes, final_debits=revisits,
                             second_debits=repeated, early=early, remaining=residual,
                             gross=gross, ratio=str(Q(backing+draw, gross)))
    assert result["direct"]["final_debits"] == rec["other_cash_debits"]
    assert result["stable"]["final_debits"] == 0
    return result


def coverage(rows, spec):
    """What could a partition prove before rounding, award and cross gates?
    Use isolated traders only. Maker and target stay in individual review.
    The signed kernel proves exactly two cells. Other variants are host models.
    """
    _, _, p, index, *_ = spec
    mid = 0
    result = {}
    for width2 in (41, 8):
        groups = defaultdict(list)
        for i, (q, e, c) in enumerate(rows[1:], 1):
            # K = e - c/q. Half-atom boundaries, signed floor.
            tick = (2*(q*e-c))//(q*width2)
            groups[i%2, q > 0, tick].append((q, e, c))
        proven = cells = clean = 0
        for (_, long, tick), group in groups.items():
            a, b = tick*width2, (tick+1)*width2
            safe = (19*p >= 10*b if long else 21*p < 10*a)
            if index or not safe or any(q*(p-e) >= 0 for q, e, c in group):
                continue
            total_q = sum(q for q, _, _ in group)
            w = sum(q*e-c for q, e, c in group)
            post = total_q*p-w
            assert post == sum(c+q*(p-e) for q, e, c in group)
            assert all(20*(c+q*(p-e)) > abs(q)*p for q, e, c in group)
            cells += 1
            proven += len(group)
            if width2 == 41 and long and tick == 3 and 88 <= p < 100:
                clean += len(group)
        result[str(width2)] = dict(rows=proven, cells=cells)
        if width2 == 41:
            mid = clean
    result["in_signed_band"] = mid
    return result

def rebound_witness(checks):
    """Two equal and opposite one-lot legs from 100 plus a separate old default.
    A market already owes 100 to a flat winner, holds 80, and has 20 bad debt.
    The short is uncollected at the dip. Compare the same final mark.
    """
    out = {}
    for label, sequence in (("no_sweep", ((100,0),)), ("sweep", ((80,0),(100,0)))):
        c, paid, basis, j, realized, funding = history((1,100,30), sequence, checks)
        gain = 100-basis+j+realized+funding
        assert gain == paid and c+gain == 30 and c+paid == 30
        assert (100+gain)-20 == 80+paid
        ratio = Q(80+paid,100+gain)
        old = 100*ratio
        new = gain*ratio
        assert old+new == 80+paid and 100+gain-old-new == 20
        out[label] = dict(cash=c, admission=c, normal_surplus=25, gain=gain,
                          original_award=str(old), rebounding_award=str(new))
    assert out["no_sweep"]["original_award"] != out["sweep"]["original_award"]
    return out


def run():
    books = []
    controls = {}
    checks = {}
    for total, lanes in [(1500, 8), (4992, 16), (10000, 32)]:
        for spec in stress.scenarios():
            for mid in range(3):
                n = total//3+int(mid < total%3)
                wire, answer, rec = stress.book(n*3, mid, lanes, spec)
                # Different labels can have identical financial inputs.
                assert controls.setdefault(wire, answer) == answer
                rec["population"] = total
                if rec["release"] == "pending":
                    rows = positions(wire)
                    rec["schedules"] = sweep(rows, spec, rec, checks)
                    rec["bounds"] = coverage(rows[:n], spec)
                books.append(rec)
    for reserve in (0, 1, 20, 30):
        for q in (-1, 1):
            for first in ((80, 0), (120, 0), (95, -8), (105, 8)):
                for last in ((100, 0), (101, 3), (89, -1)):
                    history((q, 100, 30), (first, last), checks, reserve)
    timing = rebound_witness(checks)
    compare("gpr5-control", controls)
    compare("gpr6-control", checks)
    return dict(books=books, timing=timing, matched=len(books), distinct_books=len(controls),
                collection_checks=len(checks), entries=sum(r["traders"] for r in books),
                outcomes=dict(Counter(r["release"] for r in books)))


if __name__ == "__main__":
    print(json.dumps(run(), sort_keys=True, indent=2))
