"""Checked partition experiment. Affine summaries for fixed entry, signed lots,
zero opening claims and whole-atom marks. All nontrivial scopes stay explicit.
"""
from dataclasses import dataclass, replace
from fractions import Fraction as Q
from collections import Counter
import json

from workloads import positions, stress


@dataclass(frozen=True)
class Band:
    low: int
    high: int
    limit: int = 2

    def accepts(self, p, index):
        return self.low <= p <= self.high and -self.limit <= index <= self.limit


@dataclass(frozen=True)
class Slice:
    partition: int
    version: int
    band: Band
    # Whole-source proof, aggregate loss and gain slopes, total funded cash.
    n: int
    cash: int
    lose_q: int
    lose_b: int
    win_q: int
    win_b: int

    def evaluate(self, p, index):
        assert self.band.accepts(p, index)
        # A losing leg nets recognized losses against any funding credit.
        # An open winner must first fund its own negative funding.
        lose_paid = self.lose_b - self.lose_q*(p-index)
        win_paid = max(0, self.win_q*index)
        face = self.win_q*(p-index)-self.win_b+win_paid
        return self.n, self.cash, self.lose_q+self.win_q, lose_paid+win_paid, face


def certify(partition, rows, band, version):
    lq = lb = wq = wb = cash = 0
    for q, entry, c in rows:
        assert abs(q) in (1, 2) and c >= 0
        low, high = sorted([q*(band.low-entry), q*(band.high-entry)])
        carry = band.limit*abs(q)
        if high+carry < 0:
            worst = carry-low
            lq += q
            lb += entry*q
        elif low > carry:
            worst = carry
            wq += q
            wb += entry*q
        else:
            return None  # intersects a change of sign
        # Even a zero award must leave exact normal maintenance positive.
        if 20*(c-worst) <= abs(q)*band.high:
            return None
        cash += c
    # Within the band, require all winners to have one common direction.
    if abs(wq) != sum(abs(q) for q, entry, _ in rows if q*(band.low-entry) > 0):
        return None
    return Slice(partition, version, band, len(rows), cash, lq, lb, wq, wb)


def compare(rows, p, index):
    debit = face = cash = net = 0
    for q, e, c in rows:
        open_pnl = q*(p-e)
        funding = -q*index
        paid = min(c, max(0, -funding-min(open_pnl, 0)))
        debit += paid
        gain = open_pnl+funding+paid
        assert gain >= 0
        face += gain
        cash += c
        net += q
    return len(rows), cash, net, debit, face


def barrier(pages, version, summaries, snap):
    if set(summaries) != set(range(len(pages))):
        return None
    result = [0]*5
    for j, proof in summaries.items():
        if (not proof or proof.partition != j or proof.n != len(pages[j]) or
                proof.version != version[j] or not proof.band.accepts(*snap)):
            return None
        for k, x in enumerate(proof.evaluate(*snap)):
            result[k] += x
    return tuple(result)


def matrix():
    selected = []
    for total, lanes in [(1500, 8), (4992, 16), (10000, 32)]:
        for mid in range(3):
            n = total//3+int(mid < total%3)
            for spec in stress.scenarios():
                wire, _, rec = stress.book(n*3, mid, lanes, spec)
                if rec["release"] != "pending":
                    continue
                _, _, p, index, side, *_ = spec
                # A stress band, not a universal envelope. No invalid point
                # can authorize a partial settlement.
                band = Band(86, 92) if side > 0 else Band(148, 154)
                book = positions(wire)
                rows = book[1:n]
                pages = [rows[i:i+24] for i in range(0, len(rows), 24)]
                versions = [0]*len(pages)
                proofs = {j: certify(j, part, band, 0) for j, part in enumerate(pages)}
                assert barrier(pages, versions, proofs, (p,index)) == compare(rows,p,index)
                assert barrier(pages,versions,{**proofs,0:proofs[1]},(p,index)) is None
                for mark in range(band.low, band.high+1):
                    for f in range(-band.limit, band.limit+1):
                        value = barrier(pages, versions, proofs, (mark, f))
                        assert value == compare(rows, mark, f)
                        assert value[4]-value[3] == sum(q*(mark-f-e) for q,e,c in rows)
                # Reconcile against the whole market with explicit makers
                # and a separately closed borrower.
                _, _, q, paid, face = barrier(pages, versions, proofs, (p,index))
                _, _, mq, debit, gain = compare(book[n:], p, index)
                assert q+mq+book[0][0] == 0
                assert (face+gain, paid+debit+book[0][2]) == (rec["gross"],rec["paid_in"])
                # No exact entitlement to the projected aggregate without
                # source rounding and ownership. Measure this separately.
                factor = Q(rec["held"],rec["gross"])
                inexact = 0
                for x in rows:
                    entitlement = compare([x],p,index)[4]*factor*10**12
                    inexact += int(entitlement.denominator != 1)
                selected.append(dict(population=total, market=rec["market"],
                    scenario=rec["scenario"], pages=len(pages), ordinary=n-1,
                    inexact_awards=inexact, explicit=lanes+1, paid=paid, face=face))
    assert len(selected) == 33
    return selected

def schedule(count, flow, strategy):
    """One book per market. Process up to four 24-source summaries per round.
    Deposit to an already reviewed source. A price tick also changes every
    round except under the quiet or deposit-only schedules.
    """
    band = Band(86, 92)
    specs = {s[0]: s for s in stress.scenarios()}
    wire, _, rec = stress.book(count*3, 0, 8, specs["cap_spent"])
    assert rec["release"] == "pending"
    source = positions(wire)
    rows = source[1:count]
    pages = [rows[i:i+24] for i in range(0, len(rows), 24)]
    indices = range(len(pages))
    initial = sum(x[2] for x in rows)
    changes = reads = patches = 0
    versions = [0]*len(pages)
    summaries = {}
    modified = [0]*len(pages)
    snap = (88, 0)
    limit = 3*len(pages)
    for step in range(1, limit+1):
        new = (86+step%7, step%5-2) if flow in ("market", "one", "four", "five") else snap
        if step > 1:
            if new != snap and strategy in ("restart","local"):
                summaries.clear()
            width = {"single":1, "one":1, "four":4,"five":5}.get(flow, 0)
            for j in range(width):
                q, e, c = pages[j][0]
                pages[j][0] = (q,e,c+1)
                changes += 1
                versions[j] += 1
                assert barrier(pages, versions, summaries, new) is None
                modified[j] = step
                if strategy == "restart":
                    summaries.clear()
                elif strategy == "inline" and j in summaries:
                    # Only adding funded cash. The margin bound improves
                    # and all other fields remain identical.
                    old = summaries[j]
                    assert old.version+1 == versions[j]
                    summaries[j] = replace(old, cash=old.cash+1, version=versions[j])
                    patches += 1
                else:
                    summaries.pop(j, None)
        snap = new
        queue = [j for j in indices if j not in summaries]
        if strategy == "cold_first":
            queue.sort(key=lambda j:modified[j])
        for j in queue[:4]:
            summaries[j] = certify(j, pages[j], band, versions[j])
            assert summaries[j] is not None
            reads += len(pages[j])
        answer = barrier(pages, versions, summaries, snap)
        if answer:
            now = [x for page in pages for x in page]
            assert answer == compare(now, *snap)
            assert answer[1] == initial+changes
            # The explicit debtor, makers and review terms are revalued now.
            p, f = snap
            _, _, mq, debit, gain = compare(source[count:], p, f)
            dq,e,c = source[0]
            gap = dq*(e-p+f)-c
            assert gap > 0 and dq+mq+answer[2] == 0
            assert gain+answer[4]-gap == c+answer[3]+debit
            assert not any(q == -dq and q*(p-e) >= gap for q,e,_ in source[count:])
            assert barrier(pages, versions, summaries, (93,0)) is None
            assert barrier(pages, versions, summaries, (88,3)) is None
            versions[0] += 1
            assert barrier(pages, versions, summaries, snap) is None
            break
    return dict(ordinary=len(rows), flow=flow, method=strategy, pages=len(pages),
                complete=bool(answer), rounds=step, reads=reads, deposits=changes,
                pending=len(pages)-len(summaries), patches=patches)


def movements():
    # Cover actual full-ledger movements including two defaults, current
    # insurance, withdrawals and matched reductions during the review.
    import sys
    from workloads import here
    sys.path.insert(0, str(here.parent/"gpr3"))
    import temporal as t
    result = Counter()
    for price in (87, 90, 94):
        for funding in range(-2, 3):
            ledger = t.start()
            names = sorted(i for i,a in ledger.accounts.items() if 0 in a.legs)
            pages = [names[i:i+2] for i in range(0,len(names),2)]
            coefficients = {k:t.projection(ledger,k) for k in names}
            dirty = set()
            edits = [
                ("mark", 0, price*t.S, funding*t.S), ("finalized_funding_epoch",0,1),
                ("deposit","debtor0",3), ("withdraw","short0",7),
                ("checkpoint","short1",0), ("fill","buyer","seller",0,-1,90*t.S,2),
                ("withdraw","other",2), ("sweep",0)
            ]
            for action in edits:
                # Reference oracle derives dirtiness by a complete diff. A bank
                # would need all writers to post revisions transactionally.
                before = {k:t.projection(ledger,k) for k in names}
                ledger.apply(*action)
                for j, group in enumerate(pages):
                    if any(t.projection(ledger,k) != before[k] for k in group):
                        dirty.add(j)
                result["mutations"] += 1
            assert dirty
            assert t.collect(ledger, coefficients) != t.collect(ledger,
                {k:t.projection(ledger,k) for k in names})
            for j in dirty:
                for k in pages[j]:
                    coefficients[k] = t.projection(ledger,k)
                    result["revisited"] += 1
            assert coefficients == {k:t.projection(ledger,k) for k in names}
            final = t.solve(ledger, coefficients)
            assert final["gross"] == final["reserve"]+final["shortfall"]
            result["full_matches"] += 1
    return dict(result)


def run():
    return dict(books=matrix(), movements=movements(),
                schedules=[schedule(n,flow,k) for n in (500,1664,3334)
                        for flow in ("quiet","single","market","one","four","five")
                        for k in ("restart","local","band","cold_first","inline")])


if __name__ == "__main__":
    print(json.dumps(run(),sort_keys=True,indent=2))
