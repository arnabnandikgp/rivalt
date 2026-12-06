"""Independent integer oracle for the pinned R02.3 survey and L17 archive.

The inputs are bounded fixture states. This script imports no release arithmetic.
"""
from collections import Counter
from itertools import product
import gzip
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
S = 10**12
TICK = 10**6
BPS = 10_000


def ceil(n, d):
    return -(-n // d)


def trunc(n, d):
    return (1 if n >= 0 else -1) * (abs(n) // d)


class Refusal(Exception):
    pass


def claim(pos, price, index):
    q, basis, checkpoint, trading, funding = pos
    return q * (price - index) + checkpoint - basis + trading + funding


def health(rows, marks, index, cash, fraction, reserve):
    values = [claim(pos, price, index) for pos, price in zip(rows, marks)]
    gross = sum(abs(pos[0]) * price for pos, price in zip(rows, marks))
    funded = cash * S + fraction
    equity = funded + sum(values)
    eligible = funded - reserve*S + sum(min(v, 0) for v in values)
    return (equity, BPS*equity - 500*gross, eligible, ceil(1000*gross, S*BPS)), values


def fill(pos, delta, gross, index):
    q, basis, checkpoint, trading, funding = pos
    funds = funding + checkpoint - q*index
    signed = (1 if delta > 0 else -1)*gross*S
    realized = 0
    if q*delta < 0:
        close = min(abs(q), abs(delta))
        proceeds = (-signed * close // (abs(delta)*TICK))*TICK
        realized = proceeds - ceil(basis*close, abs(q)*TICK)*TICK
    return q+delta, basis+signed+realized, (q+delta)*index, trading+realized, funds


def participant(rows, marks, index, cash, frac, reserve, extra, cap, risk, held, delta, gross, fee):
    if reserve > cash:
        raise Refusal("Bounds")
    if cash-fee < reserve:
        raise Refusal("Debt")
    new = fill(rows[0], delta, gross, index)
    if abs(new[0]) > cap:
        raise Refusal("Bounds")
    pre, values = health(rows, marks, index, cash, frac, reserve)
    post, changed = health([new, *rows[1:]], marks, index, cash-fee, frac, reserve)
    reduces = new[0]*rows[0][0] >= 0 and abs(new[0]) < abs(rows[0][0])
    if held and not reduces:
        raise Refusal("Minimum")
    margin = post[3] + extra + (0 if reduces else ceil(abs(new[0])*marks[0]*risk, S*BPS))
    if post[2] < S*margin:
        def safety(h, claims):
            withheld = sum(max(claims[i], 0) for i in held)
            return (h[1], min(h[0], 0), min(h[2], 0),
                    h[1]-withheld*BPS, min(h[0]-withheld, 0))
        if not reduces or any(a < b for a, b in zip(safety(post, changed), safety(pre, values))):
            raise Refusal("Minimum")
    return (cash-fee, *new, *pre, *post), (delta, -fee, changed[0]-values[0])


def survey(line):
    f = line.split()
    q0,q1,q2,cash,res,extra,x,y,p1,p2,cents,index,carry,bits,n,nheld = map(int,f[:16])
    scale_mark = 100*S+cents*S//100
    def position(q, offset):
        return (q, q*(99*S+TICK), q, trunc(carry*S,3)+offset, trunc(-index*S,13))
    other = []
    for i in range(1,n):
        q,b,j,t,d = position(int(i % 4 == 0), i*S//2)
        other.append((q,b,j,(1 if i%2 else -1)*abs(t),d))
    mode = (bits >> 2) % 5
    held = [0] if mode == 0 else ([1] if mode == 1 and n>1 else ([0,1] if mode==2 and n>1 else []))
    assert len(held) == nheld
    direction = 1 if bits & 128 else -1
    gross = x*p1 + y*p2
    fee = ceil(gross, 5000)
    quantity = x+y
    counts = Counter(cases=1)
    counts[f"rows_{n}"] += 1
    values = []
    try:
        if not quantity:
            raise Refusal("Bounds")
        if bits % 29 == 0 or bits % 31 == 0:
            raise Refusal("Minimum")
        values.append(participant([position(q0,0), *other], [scale_mark]+[47*S+TICK]*(n-1), index,
            cash+(2000 if bits&32 else 0),0,res,extra,100,0,held,direction*quantity,gross,fee))
        if x:
            values.append(participant([position(q1,2)],[scale_mark],index,cash,cents*S//100,res,0,
                (bits>>8)%14,bits%3001,[0] if bits&64 else [],-direction*x,x*p1,0))
        if y:
            values.append(participant([position(q2,-4)],[scale_mark],index,cash+extra,0,0,0,
                100,bits%3001,[],-direction*y,y*p2,0))
        assert tuple(sum(a) for a in zip(*(entry[1] for entry in values))) == (0,-fee,0)
        expected = "OK"
        assert [v for result,_ in values for v in result] == list(map(int, f[17:])), f[:17]
        counts["accepted_position_transitions"] += len(values)
        counts["accepted_cross_routes"] += int(n>1)
        counts["accepted_restricted_routes"] += int(bool(held or (bits&64 and x)))
        counts["accepted_routes_with_reversal"] += int(any(q*(q+d)<0 for q,d in
            [(q0,direction*quantity),(q1,-direction*x),(q2,-direction*y)]))
    except Refusal as e:
        expected = str(e)
    assert expected == f[16], (f[:17],expected)
    counts[expected] += 1
    return counts


def survey_report(path):
    counts = Counter()
    with gzip.open(path,"rt") as fh:
        for line in fh:
            counts.update(survey(line))
    assert counts["cases"] == 12000
    return dict(sorted(counts.items()))


def l17_report(path):
    counts = Counter()
    with gzip.open(HERE.parent/"raw/release-l17.jsonl.gz","rt") as fh:
        control = {(o["width"],o["seed"],int(o["buy"]),o["quantity"]):o for o in map(json.loads,fh)}
    with gzip.open(path,"rt") as fh:
        for line in fh:
            width,seed,buy,quantity,net,*other = map(int,line.split())
            q0,q1,q2,visits,priced,me,mh,te,th = other
            row = control.pop((width,seed,buy,quantity))
            books = row["books"]
            optimum = None
            all_count = inside = 0
            for lots in product(range(quantity+1),repeat=width):
                ids = tuple(i for i,z in enumerate(lots) if z)
                if sum(lots)!=quantity or len(ids)>2:
                    continue
                all_count += 1
                if any(z > min(b["depth"],b["base_cap"]) for z,b in zip(lots,books)):
                    continue
                inside += 1
                gross = sum(z*b["anchor"]+(1 if buy else -1)*b["slope"]*z*(z-1)//2 for z,b in zip(lots,books))
                fee = ceil(gross,5000)
                cost = gross + (fee if buy else -fee)
                rank = (cost if buy else -cost,len(ids),ids,tuple(-z for z in lots))
                if optimum is None or rank < optimum[0]:
                    optimum = rank, cost, lots
            assert (visits,priced)==(all_count,inside)
            assert (net,tuple((q0,q1,q2)[:width])) == ((optimum[1],optimum[2]) if optimum else (0,(0,)*width))
            witness = row["witness"]
            assert (witness["all_in"] if witness else 0)==net
            counts.update(orders=1,feasible=int(bool(optimum)),release_filled=int(row["outcome"]=="fill"),
                          all_allocations=visits,after_domain=priced,maker_checks=me,maker_hits=mh,
                          trader_checks=te,trader_hits=th)
    assert not control and counts["orders"]==768
    return dict(counts)
