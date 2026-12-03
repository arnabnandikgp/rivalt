"""P08 signed frozen equity, exact custody and disjoint claim/refund reserves."""
from copy import deepcopy
from fractions import Fraction
from math import ceil
from pathlib import Path
from random import Random
import subprocess
import unittest
from ledger import SCALE as S, Rejected
from receipts import Member, ReceiptMarket, interval_reserves

def mixed(insurance=125, capacity=25):
    # Both entries come from the combined cost of whole lots at integral prices.
    members = [Member("long4",4,2005*S,0,0,100),
               Member("long21",21,Fraction((21*2005+200)*S,21),0,0,100)]
    receiver = Member("backstop",-2,2010*S,0,-3*S,6000)
    return ReceiptMarket(members,receiver,2005*S,0,0,insurance,capacity)

class CollectiveReceipts(unittest.TestCase):
    def refused(self, book, *op):
        before = deepcopy(book.__dict__)
        with self.assertRaises(Rejected):
            book.apply(*op)
        self.assertEqual(book.__dict__,before)

    def test_two_opposite_residuals_and_a_receiver_with_prior_pnl(self):
        for order in [("long4","long21"),("long21","long4")]:
            w=mixed()
            before=deepcopy(w.rows)
            w.apply("commit",1,1980*S,2010*S)
            self.assertEqual(w.rows,before)
            self.assertEqual(w.receiver.q,23)
            self.assertEqual(w.totals(),(0,200*S,325*S,125*S))
            w.apply("mark",1800*S,-2*S)
            self.assertEqual(w.totals(),(0,200*S,325*S,125*S))
            self.refused(w,"finalize",1)
            self.refused(w,"materialize",2,order[0])
            for key in order:
                prior=w.totals()
                w.apply("materialize",1,key)
                expected=(-100*S,-100*S,0) if key=="long4" else (100*S,0,-100*S)
                self.assertEqual(tuple(y-x for x,y in zip(prior[1:],w.totals()[1:])),expected)
                self.refused(w,"materialize",1,key)
            w.apply("finalize",1)
            self.assertEqual((w.available,w.insurance,w.released,w.totals()),(200*S,25,{"long4":100*S},(0,200*S,200*S,0)))
            self.refused(w,"finalize",1)

    def test_cap_insurance_and_rebound_reject_before_any_state_changes(self):
        for w in [mixed(124),mixed(capacity=22)]:
            self.refused(w,"commit",1,1980*S,2010*S)
        w=mixed()
        w.apply("mark",2200*S,0)
        self.refused(w,"commit",1,1980*S,2010*S)
        w.apply("mark",2005*S,0)
        self.refused(w,"commit",2,1980*S,2010*S)

    def test_random_materialization_counts_one_ten_and_one_hundred(self):
        for n in (1,10,100):
            members = [Member(str(i),100//n,2010*S,0,0,1000//n) for i in range(n)]
            w=ReceiptMarket(members,Member("backstop",0,0,0,0,25_000),2005*S,0,0,0,100)
            w.apply("commit",1,2000*S,2005*S)
            self.assertEqual(w.receiver.q,100)
            self.assertEqual(w.rows,{m.identity:m for m in members})
            Random(8100+n).shuffle(members)
            for m in members:
                w.apply("materialize",1,m.identity)
            w.apply("finalize",1)
            self.assertEqual((sum(w.released.values()),w.available),(500*S,500*S))

    def test_reoccupy_cell_while_old_claims_are_funded_and_materialize_during_default(self):
        w=mixed(300,capacity=30)
        w.apply("commit",1,1980*S,2010*S)
        self.refused(w,"open_pair","long4",1,500,500)
        w.apply("mark",2200*S,0)
        # One taker atom is actually charged. K=2200-220=1980.
        w.apply("open_pair","newlong",1,221,300)
        self.refused(w,"commit",2,1980*S,2010*S)
        w.apply("mark",2005*S,0)
        w.apply("commit",2,1980*S,2010*S)
        self.refused(w,"materialize",1,"newlong")
        w.apply("restrict")
        self.refused(w,"commit",3,1980*S,2010*S)
        for generation, who in [(2,"newlong"),(1,"long21"),(1,"long4")]:
            w.apply("materialize",generation,who)
        for generation in [2,1]:
            w.apply("finalize",generation)
        self.assertEqual(w.released,{"newlong":25*S,"long4":100*S})
        self.assertEqual(w.insurance,200)

    def test_rust_reserves_against_individually_enumerated_rational_keys(self):
        for quantum in (1,10**6):
            rng=Random(80103)
            inputs, expected=[],[]
            for i in range(1024):
                count=rng.randint(1,12)
                sign=rng.choice((-1,1))
                index=rng.randrange(-3*S,3*S)
                mark=2005*S
                low=mark-index-rng.randint(-4,24)*S
                high=low+20*S
                members=[]
                for j in range(count):
                    q=sign*rng.randint(1,5)
                    cash=rng.randint(0,30)
                    fraction=rng.randrange(S)
                    # Select an integral signed cost in the canonical rational-key interval.
                    weight=q*low+sign*rng.randrange(abs(q)*(high-low))
                    realized=rng.randint(-7*S,7*S)
                    checkpoint=rng.randrange(-S,S)
                    entry=Fraction(weight+q*checkpoint+cash*S+fraction+realized,q)
                    members.append(Member(str(j),q,entry,checkpoint,realized,cash,fraction))
                q=sum(m.q for m in members)
                weight=int(sum(m.q*m.key() for m in members))
                cash=sum(m.funded() for m in members)
                pool=rng.randrange(300)*S
                insurance=rng.randrange(300)
                claim,deficit,exact=interval_reserves(members,low,high,mark,index)
                draw=ceil(Fraction(deficit,S))
                refund=draw*S-(deficit if exact else 0)
                available=pool+cash+draw*S-claim-refund
                equity=sum(m.funded()+m.claim(mark,index) for m in members)
                inputs.append("receipt-reserves "+" ".join(map(str,[q,weight*quantum,low*quantum,high*quantum,mark*quantum,index*quantum,cash*quantum,pool*quantum,insurance,count])))
                expected.append("reject" if draw>insurance or available<0 else " ".join(map(str,[int(equity)*quantum,claim*quantum,deficit*quantum,draw,claim*quantum,refund*quantum,available*quantum])))
            self.assertGreater(expected.count("reject"),100)
            self.assertGreater(len(expected)-expected.count("reject"),100)
            path=Path(__file__).resolve().parents[2]/"crates/financial-core/Cargo.toml"
            cmd=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(path),"--example","oracle_compare"]
            if quantum>1: cmd+=["--features","exact-lane-cash"]
            rows=subprocess.run(cmd,input="\n".join(inputs)+"\n",text=True,capture_output=True,check=True).stdout.splitlines()
            self.assertEqual(len(rows),len(inputs))
            for inp,want,actual in zip(inputs,expected,rows):
                self.assertEqual("reject" if actual.startswith("reject ") else actual,want,inp)
