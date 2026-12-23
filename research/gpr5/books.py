"""Independent economic oracle for the two funded bank experiments.
Use release Python legs, rational owner rights and physical transfers.
No Rust planner, risk-stripe counters, receipt decoding or tick arithmetic.
"""
from fractions import Fraction as F
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Leg, Market


def fee(q, price):
    return (abs(q)*price + 4999)//5000


def expected(kind, count):
    assert kind in ("stack", "hybrid", "control")
    group = kind == "hybrid"
    assert count % 12 == 0
    n = count * (2 if group else 1)
    first_fee = fee(n, 120)
    gross = first_fee + (count+2 if group else 2*count)
    cap = n//3
    insurance = 1
    first_draw = min(cap, insurance + gross//4)
    principal = (16*n-1 if group else 31*n//2)-first_draw
    cash = dict(A=principal+first_fee, B=146 if group else 60*n,
                C=57 if group else 20*n+first_fee, M=60*n, R=30*n)
    cash.update({i: 42 for i in range(count)})
    legs = {k: Leg() for k in cash}
    market = Market(120)
    journal, sealed, live = [], [], {}
    fees = swept = transfers = reserve = 0
    vault = sum(cash.values())
    physical = vault+insurance
    states = local = 0

    def audit():
        nonlocal states
        states += 1
        held = sum(sum(a.values()) for a in sealed)
        assert sum(l.lots for l in legs.values()) == 0
        assert sum(cash.values())+held+fees == vault
        assert vault+insurance == physical
        assert all(c >= 0 for c in cash.values()) and insurance >= 0
        assert held == reserve
        assert sum(leg.claim(market) for leg in legs.values()) + held - reserve + sum(journal) == 0
        assert all(0 <= locked <= sum(x.get(owner,0) for x in sealed) for owner,locked in live.items())

    def trade(who, q, p):
        nonlocal fees, local
        market.price = p
        pair = [legs[who],legs["M"]]
        def side():
            return (sum(l.lots for l in pair),sum(l.claim(market) for l in pair),
                    cash[who]+cash["M"]+fees)
        before_state = side()
        for owner, size in ((who, q), ("M", -q)):
            l = legs[owner]
            before = l.lots
            l.fill(size,p,0)
            if owner in live and size*before < 0:
                live[owner] *= F(max(0,abs(before)-abs(size)),abs(before))
        cost = fee(q,p)
        fees += cost
        cash[who] -= cost
        # Matched pair and fee are the only changes during a homogeneous wave.
        assert cash[who] >= 0 and legs[who].lots in (-2,-1,0,1,n,-n,-2*n)
        assert side()==before_state
        local += 1
        if not isinstance(who,int):
            audit()

    def sweep():
        nonlocal fees, swept, vault, insurance
        value = (fees+swept)//4-swept
        swept += value
        fees -= value
        vault -= value
        insurance += value
        audit()

    def cutoff(debtor, receiver, p):
        nonlocal insurance, vault, transfers, reserve
        market.price = p
        face, collected, remaining = {}, 0, 0
        for name, leg in legs.items():
            current = leg.claim(market)
            assert current.denominator == 1
            if current > 0:
                face[name] = int(current)
            if current < 0:
                debit = min(cash[name], int(-current))
                collected += debit
                cash[name] -= debit
                if debit < -current:
                    assert name == debtor
                    remaining = int(-current)-debit
            if leg.lots:
                leg.entry = F(p)
            leg.trading = 0
        assert remaining > 0 and legs[debtor].lots == n and not legs[receiver].lots
        assert all(legs[k].lots != -n or face.get(k,0) < remaining for k in legs)
        legs[debtor].fill(-n,p,0)
        legs[receiver].fill(n,p,0)
        draw = min(insurance, cap-transfers, remaining)
        insurance -= draw
        transfers += draw
        vault += draw
        resource = collected+draw
        total = sum(face.values())
        assert total == collected + remaining
        rights = {k:F(v*resource,total) for k,v in face.items()}
        assert all(x.denominator == 1 for x in rights.values())
        for k,v in rights.items():
            if legs[k].lots:
                live[k] = live.get(k,0)+v
        reserve += resource
        sealed.append(rights)
        journal.extend([draw, -remaining, sum(face[k]-v for k,v in rights.items())])
        audit()
        return [p,0,total,resource]

    def pay(who):
        nonlocal reserve,local
        before = (cash[who]+reserve, sum(g.get(who,0) for g in sealed)-reserve)
        assert not live.get(who,0) and not legs[who].lots
        amount = sum(g.pop(who,0) for g in sealed)
        assert amount > 0
        reserve -= amount
        cash[who] += amount
        assert (cash[who]+reserve,-reserve)==before
        local += 1
        return amount

    trade("A",n,120)
    for i in range(count):
        trade(i, -(1+i%2) if group else -1,
              (118 if i<count//2 else 122) if group else 120)
    audit()
    if group:
        trade("B",-1,86)
        trade("C",-1,154)
    else:
        for i in range(count):
            trade(i,1,90)
        audit()
    assert fees == gross
    market.price = 90
    audit()
    sweep()
    market.price = 88 if group else 89
    assert -legs["A"].claim(market) > cash["A"] + min(insurance,cap)
    if kind == "control":
        assert legs["M"].claim(market)==n and legs["M"].lots==-n
        return dict(n=n, principal=principal, held=0, unresolved=31*n-principal,
                    insurance=insurance, deficit_after_capacity=31*n-principal-first_draw)
    terms = [cutoff("A","R",market.price)]
    if group:
        assert [live[k] for k in ("C","M")] == [33,16*(n//4-2)]
        assert cash["B"] == 143 and not live.get("B")
        assert all(live[i] == (15 if i<count//2 else 17)*(1+i%2) for i in range(count))
        # First short closes at the cutoff and its actual owner collects.
        trade(0,1,88)
        assert pay(0) == 15 and cash[0] == 55
    else:
        # Independently funded second backstop.
        cash["T"], legs["T"] = 30*n, Leg()
        vault += 30*n
        physical += 30*n
        trade("C",n,120)
        sweep()
        assert pay(0) == 15
        audit()
        terms.append(cutoff("C","T",89))
        assert live["M"] == 41*n//2
        trade("B",-n,89)
        assert live["M"] == F(41*n,4)
        trade("B",-n,89)
        assert pay("M") == 41*n//2
        for i in range(1,count):
            assert pay(i) == 15
        assert not any(sealed)
    audit()
    return dict(n=n, principal=principal, terms=terms, insurance=insurance,
                held=int(sum(sum(x.values()) for x in sealed)), draw=transfers,
                journal=list(map(int,journal)), maker_cash=int(cash["M"]),
                maker_lots=legs["M"].lots, fees=fees, checked_snapshots=states,local_checks=local)


if __name__=="__main__":
    for variant in ("control","stack","hybrid"):
        for size in (12,1500,4992):
            print(variant,size,expected(variant,size))
