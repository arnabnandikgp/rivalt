"""Full-book rational oracle for the isolated, fixed-cutoff candidate.

Every claim is in *internal units*. No production arithmetic, summary counters,
keeper estimates or net-claims identity are used to compute G or entitlements.
"""
from dataclasses import dataclass, replace
from fractions import Fraction as F
from collections import defaultdict
from math import floor

UNIT = 10**12


@dataclass(frozen=True)
class Row:
    owner: int
    cash: int
    q: int = 0
    basis: int = 0
    checkpoint: int = 0
    realized: int = 0
    funding: int = 0
    reserved: int = 0

    def legs(self, p, f):
        return self.realized, self.q*p - self.basis, self.funding+self.checkpoint-self.q*f


def classify(row, price, index):
    # Same-market realized netting after crystallizing losing trades and funding.
    # Any debt is collected before offsetting the remaining open benefit locally.
    r, u, h = row.legs(price, index)
    due = r + min(u, 0) + h
    assert not row.reserved
    paid = min(row.cash, max(-due, 0))
    after = due + paid
    face_open = max(0, max(0, u) + min(0, after))
    debt = max(0, -after - max(0, u))
    assert not (debt and row.q), "unresolved open bankruptcy"
    return paid, debt, max(0, after), face_open


def census(rows, p, f, available, injection=0):
    # All other generations, receipt principal, refunds and fees excluded at source.
    assert sum(a.q for a in rows) == 0
    assert sum(sum(a.legs(p, f)) for a in rows) == available
    pool, bad = available + injection, 0
    owners = defaultdict(int)
    closed, locked = [], []
    for a in rows:
        paid, debt, free, tied = classify(a, p, f)
        pool += paid
        bad += debt
        owners[a.owner] += free+tied
        closed.append(free)
        locked.append(tied)
    gross = sum(owners.values())
    assert gross or not bad, "cannot remove debt without eligible face"
    coef = min(F(1), F(pool, gross)) if gross else F(1)
    awards = {key: floor(face*coef) for key, face in owners.items()}
    dust = min(gross, pool) - sum(awards.values())
    # Signed journal operations have separate causes, including write-off,
    # injection, impairment and removal of rounding residue from settlement.
    journal = dict(injection=injection, writeoff=-bad, impairment=gross-min(gross, pool))
    assert sum(awards.values()) - (pool-dust) + sum(journal.values()) == 0
    return gross, min(pool, gross), bad, awards, dust, closed, locked


def receiver(book, i, j, p, f, capacity, stress, im):
    """Transfer the signed lots. No haircut, insurance advance or synthetic hedge."""
    a, b = book[i], book[j]
    assert i != j and a.q and not a.reserved and not b.q
    assert a.cash + sum(a.legs(p, f)) < 0
    assert abs(a.q) <= capacity and b.cash - b.reserved >= stress + im*abs(a.q)*p
    old = sum(sum(x.legs(p, f)) for x in book)
    out = list(book)
    out[i] = Row(a.owner, 0, realized=sum(a.legs(p, f))+a.cash)
    out[j] = replace(b, q=a.q, basis=a.q*p, checkpoint=a.q*f)
    assert sum(r.q for r in out) == sum(r.q for r in book)
    assert sum(r.cash for r in out)+a.cash == sum(r.cash for r in book)
    assert sum(sum(x.legs(p, f)) for x in out) == old+a.cash
    return out, a.cash


def svm_book(n, sign=1, active=0, mark=100, funding=0, loss=2):
    """Reconstruct the signed bank independently of the TS wire/account builder."""
    # n nonnegative flat sources. First two share an owner.
    p = mark*UNIT
    gain = loss*UNIT
    f = funding*UNIT
    rows = [Row(0, UNIT, sign, sign*p+gain, sign*f), Row(1, 100*UNIT),
            Row(2, 11*UNIT, -sign, -sign*p-gain, -sign*f), Row(3, 12*UNIT, realized=-3*UNIT)]
    rows += [Row(4 if i < 2 else 4+i, 0, realized=(2 if i == 0 else 1)*UNIT)
             for i in range(n)]
    # Flat gains were partly collected before the shock. Remaining 3 are collectible.
    for i in range(active):
        q = 1 if i % 2 == 0 else -1
        rows.append(Row(10000+i, 100*UNIT, q, q*p-UNIT, 0 if i == 0 else q*f))
    if funding:
        rows[6] = replace(rows[6], funding=f)
    old_pool = (n-2+active)*UNIT
    post, paid = receiver(rows, 0, 1, p, f, 1, UNIT, F(1,10))
    g, s, d, awards, dust, _, locked = census(post, p, f, old_pool+paid)
    assert locked[2] == gain
    return dict(n=n, sign=sign, active=active, mark=mark, funding=funding, loss=loss, gross=str(g), reserve=str(s), bad=str(d),
                alice=str(awards[4]), opposite=str(awards[2]), dust=str(dust))


if __name__ == "__main__":
    import json
    print(json.dumps([svm_book(*x) for x in [(2,1),(16,-1),(64,1),(1500,1),(2,1,64),(2,-1,64,102),(2,1,1500),(16,1,64,100,1,41)]], indent=2))
