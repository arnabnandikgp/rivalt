"""Exact side-factor algebra against individually closed whole lots on divisible books."""
from dataclasses import dataclass
from fractions import Fraction
import json


@dataclass
class Factor:
    a: Fraction = Fraction(1)
    dp: Fraction = Fraction(0)
    df: Fraction = Fraction(0)

    def reduce(self, keep, mark, funding):
        assert self.a > 0 and 0 <= keep < 1
        removed = self.a * (1 - keep)
        self.a -= removed
        self.dp += removed * mark
        self.df += removed * funding


class LotOracle:
    def __init__(self, quantity, price, funding, side):
        self.side = side
        self.lots = [(price, funding)] * quantity
        self.trading = self.funding = 0

    def close(self, keep, mark, index):
        remain = keep * len(self.lots)
        assert remain.denominator == 1
        for entry, start in self.lots[int(remain):]:
            self.trading += self.side * (mark-entry)
            self.funding += self.side * (start-index)
        del self.lots[int(remain):]

    def state(self):
        return (self.side * len(self.lots), self.side * sum(x for x,_ in self.lots),
                self.side * sum(y for _,y in self.lots), self.trading, self.funding)


class Checkpoint:
    def reset(self, factor, state):
        assert factor.a > 0
        q, basis, funding_basis, self.trading, self.funding = state
        self.n,self.b,self.j = (v / factor.a for v in (q,basis,funding_basis))
        self.a,self.dp,self.df = factor.a,factor.dp,factor.df

    def evaluate(self, factor):
        cut = self.a-factor.a
        return (self.n*factor.a, self.b*factor.a, self.j*factor.a,
            self.trading + self.n*(factor.dp-self.dp) - self.b*cut,
            self.funding - self.n*(factor.df-self.df) + self.j*cut)


def trial(side):
    factor = Factor()
    owners = []
    def join(size,price,index):
        oracle = LotOracle(size,price,index,side)
        checkpoint = Checkpoint()
        checkpoint.reset(factor,oracle.state())
        owners.append((oracle,checkpoint))
    join(8,101,-1)
    join(16,99,2)
    observations=[]
    for step,(keep,mark,index) in enumerate([(Fraction(1,2),102,3),(Fraction(1,2),98,-2),
                                              (Fraction(0),105,1)]):
        if step==1:
            join(6,100,3)
        factor.reduce(keep,mark,index)
        for oracle,checkpoint in owners:
            oracle.close(keep,mark,index)
            assert checkpoint.evaluate(factor)==oracle.state()
        if step==0:
            # Only one original owner materializes. The other skips two successive checkpoints.
            oracle,checkpoint=owners[0]
            checkpoint.reset(factor,checkpoint.evaluate(factor))
            assert checkpoint.evaluate(factor)==oracle.state()
        observations.append(dict(factor=str(factor.a),mark=mark,funding_index=index,
            lots=[oracle.state()[0] for oracle,_ in owners],
            realized_trading=[oracle.trading for oracle,_ in owners],
            realized_funding=[oracle.funding for oracle,_ in owners]))
    assert all(oracle.state()[0]==0 for oracle,_ in owners)
    # New positions start in a fresh factor generation after termination.
    factor=Factor()
    owners.clear()
    join(1,107,4)
    assert owners[0][1].evaluate(factor)==(side,107*side,4*side,0,0)
    return observations


if __name__=="__main__":
    print(json.dumps({name:trial(side) for name,side in (("long",1),("short",-1))},indent=2))
