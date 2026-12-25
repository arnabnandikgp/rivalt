"""Exact, independent unit prices. Compare accepted post states as well as refusals."""
from collections import Counter
from fractions import Fraction
from itertools import product
import json
import subprocess

from reference import HERE, Leg, Market, SCALE, fee, integer


def oracle(row):
    sign, q, entry, index, cash, half, n, price, maker_cash, wave = row
    m = Market(100*SCALE,index=index*SCALE)
    leg = Leg()
    leg.fill(sign*q,entry*SCALE,0)
    funds = Fraction(2*cash+half,2)
    if funds + Fraction(leg.claim(m),SCALE) <= 5*q:
        return "-"
    leg.fill(-sign*n,price*SCALE,m.index)
    maker = Leg()
    maker.fill(sign*n,price*SCALE,m.index)
    charge = fee(n,price)
    if cash < charge or maker_cash+min(0,Fraction(maker.claim(m),SCALE)) < 12*n:
        return "-"
    equity = funds-charge + min(0,Fraction(leg.claim(m),SCALE))
    if equity < 10*(q-n)+2:
        return "-"
    take = q-n+wave <= 10 and equity >= 10*(q-n+wave)+2
    expected = [leg.lots,Fraction(leg.lots*leg.entry,SCALE),Fraction(leg.trading,SCALE),Fraction(leg.funding,SCALE),
                Fraction(leg.lots*leg.checkpoint,SCALE),cash-charge,maker.lots,int(take)]
    return " ".join(str(integer(x)) for x in expected)


def grid():
    for sign,q,entry,index,half,slip in product((1,-1),range(1,11),(98,100,102),
                                               (-1,0,1),(0,1),(-1,0,1,3)):
        for n in range(1,q+1):
            # Cover constrained and roomy counterparties, next demands and initial IM.
            for cash,maker_cash,next_size in ((5*q,1000,1),(10*q+2,12*n,3),(10*q+2,1000,3),
                                                (110,1000,5),(125,1000,10)):
                yield sign,q,entry,index,cash,half,n,100-sign*slip,maker_cash,next_size


def main():
    data = list(grid())
    stdin = "".join(" ".join(map(str,row))+"\n" for row in data)
    result = subprocess.run(["cargo","run","--manifest-path",str(HERE/"Cargo.toml"),"--offline","--locked",
                             "--quiet"],text=True,input=stdin,stdout=subprocess.PIPE,check=True)
    counts = Counter()
    for row,reply in zip(data,result.stdout.splitlines(),strict=True):
        expected = oracle(row)
        assert reply == expected, (row,expected,reply)
        counts["comparisons"] += 1
        counts["refused" if reply=="-" else "accepted_then_take" if reply.endswith(" 1") else "accepted_then_blocked"] += 1
    assert len(counts) == 4
    print(json.dumps(counts,indent=2,sort_keys=True))


if __name__ == "__main__":
    main()
