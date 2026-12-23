"""Independent virtual-lot replay of the common proportional release rule."""
from collections import Counter
from fractions import Fraction as Q
from random import Random
import json

UNIT = 10**12


def replay():
    rng = Random(150052)
    stats = Counter()
    # Each lot owns a weight and a list of rights issued while it was open.
    # A reduction retires the same proportion of every original lot.
    # The constant-state candidate tracks only total credited and locked.
    for _ in range(2048):
        q = rng.choice([-1,1])*rng.randint(1,8)
        lots = [[Q(1),[]] for _ in range(abs(q))]
        escrow = balance = locked = paid = 0
        sealed = []
        for step in range(25):
            action = "award" if not step else rng.choice(["award","add","reduce","reverse","close"])
            if action=="award":
                amount = rng.randint(1,400)*UNIT
                for weight,awards in lots:
                    awards.append(Q(amount,abs(q)))
                escrow += amount
                balance += amount
                locked += amount
                sealed.append(amount)
            else:
                old = q
                side = 1 if q>0 else -1
                if action=="add":
                    size = rng.randint(1,6)
                    lots.extend([Q(1),[]] for _ in range(size))
                    q += side*size
                else:
                    size = (rng.randint(1,abs(q)) if action=="reduce" else
                            abs(q) + (rng.randint(1,4) if action=="reverse" else 0))
                    q -= side*size
                    retired = min(abs(old),size)
                    # Reference uses individual unrounded fractions. A refused
                    # transition changes neither the reference nor the candidate.
                    proposed = locked * max(0,abs(old)-size)
                    if proposed%abs(old):
                        q = old
                        stats["inexact_refused"] += 1
                        continue
                    for lot in lots:
                        lot[0] -= lot[0]*Q(retired,abs(old))
                    if size>=abs(old):
                        lots = [[Q(1),[]] for _ in range(abs(q))]
                    locked = proposed//abs(old)
            assert sum(x[0] for x in lots)==abs(q)
            assert sum(w*sum(a) for w,a in lots)==locked
            assert 0<=locked<=balance==escrow==sum(sealed)-paid
            stats[action] += 1
            if q==0:
                # In this model there are no other debts or orders. No
                # earlier locked tranche is paid separately from its source.
                paid += balance
                escrow -= balance
                balance = 0
                assert paid==sum(sealed) and escrow==locked==0
                stats["paid"] += 1
                break
            if len(sealed)>1 and 0 < locked < balance:
                stats["mixed_partial"] += 1
        else:
            stats["still_open"] += 1
    assert stats["paid"]+stats["still_open"]==2048
    assert min(stats[k] for k in ("reverse","mixed_partial","inexact_refused","close"))>0
    return dict(stats)


if __name__=="__main__":
    print(json.dumps(replay(),sort_keys=True,indent=2))
