from copy import deepcopy
import unittest

from ledger import Journal, Ledger, Rejected, SCALE
from scenarios import cross_payment, golden, golden_relayed, payout_limits, scarce, timing


class ReferenceTests(unittest.TestCase):
    def test_golden_and_cadence(self):
        self.assertEqual(golden()["ending_vault_atoms"],"1550000000")
        self.assertEqual(golden(2)["fees_atoms"],"6080000")
        result=timing()
        self.assertEqual(result["interval_at_dip"],["0","0"])
        self.assertEqual(result["interval_after_rebound"],["20000000","20000000"])
        result=scarce()
        self.assertEqual(result["market_id"]["remaining_debt_atoms"],["0","40000000"])
        self.assertEqual(result["proportional_experiment"]["remaining_debt_atoms"],["20000000","20000000"])

    def test_neutral_maker_pays_no_fee_or_residual_claim(self):
        last = golden_relayed()[-1]
        self.assertEqual(last["fees"], "12160000")
        self.assertEqual(last["cash"], ["0", "1100000000", "450000000"])
        self.assertEqual((last["pool"], last["claims"]), ("0", ["0"]*4))

    def test_cross_market_debt_and_partial_payment(self):
        self.assertEqual(cross_payment(), dict(cash="97", btc_pool="5", eth_pool="3",
                                              eth_fraction=str(SCALE//2), balances=["0","44"]))

    def test_scarce_pool_and_partial_close(self):
        final = payout_limits()[-1]
        self.assertEqual(final["pool"], "300000000")
        self.assertEqual(final["cash"][2],"660000000")
        self.assertEqual(final["fees"],"9960000")

    def test_fee_sweep_preserves_exposure_claims_and_physical_custody(self):
        w = Ledger({0: 100*SCALE, 1: 100*SCALE})
        for name in ("a", "b"):
            w.apply("deposit", name, 200)
        w.apply("insurance_top_up", 0, 11)
        w.apply("insurance_surplus", 0, 7)
        for i in range(5):
            w.apply("fill", "a", "b", 0, 1 if i%2 == 0 else -1, 100*SCALE, 2)
        claims = w.totals()
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, "no accrued"):
            w.apply_atomic([("sweep", 0), ("sweep", 0)])
        self.assertEqual(w.__dict__, before)
        with self.assertRaises(Rejected):
            w.apply("sweep", 1)
        w.apply("sweep", 0)
        self.assertEqual(w.totals(), claims)
        self.assertEqual((w.vault, w.markets[0].fees, w.markets[0].insurance_vault, w.markets[0].insurance_funded),
                         (399, 4, 19, 12))
        for i in range(3):
            w.apply("fill", "a", "b", 0, -1 if i%2 == 0 else 1, 100*SCALE, 2)
        w.apply("sweep", 0)
        self.assertEqual((w.vault,w.markets[0].fees,w.markets[0].insurance_funded),(398,6,13))
        self.assertEqual(w.totals(), claims)
        damaged = deepcopy(w)
        damaged.markets[1].insurance_funded += 1
        with self.assertRaises(Rejected):
            damaged.audit()

    def test_final_dust_and_repeat(self):
        w=Ledger({0:SCALE})
        for a in ("a","b"):
            w.apply("deposit",a,2)
        w.apply("fill","a","b",0,1,SCALE,0)
        w.apply("mark",0,600_000,0)
        w.apply("fill","a","b",0,-1,600_000,0)
        w.apply("collect","a")
        self.assertEqual((w.markets[0].pool_fraction,w.markets[0].dust),(400_000,600_000))
        self.assertEqual(w.totals()[0],(0,400_000,400_000,0))
        self.assertEqual(w.accounts["a"].cash,1)
        w.apply("collect","a")
        self.assertEqual(w.accounts["a"].cash,1)
        w.apply("withdraw","a",1)
        with self.assertRaises(Rejected):
            w.apply("pay","b",0,1,1)

    def test_corruption_and_provenance(self):
        w=Ledger({0:SCALE,1:SCALE})
        w.apply("deposit","a",20)
        w.apply("deposit","b",20)
        w.apply("fill","a","b",0,3,SCALE,0)
        w.apply("mark",0,2*SCALE,0)
        w.apply("collect","b")
        w.apply("recovery",0,5)
        for corrupt in ("exposure","cash","omitted debit","wrong market","false reason","missing journal"):
            bad=deepcopy(w)
            if corrupt=="exposure": bad.accounts["a"].legs[0].lots+=1
            if corrupt=="cash": bad.accounts["a"].cash+=1
            if corrupt=="omitted debit": bad.markets[0].pool+=1
            if corrupt=="wrong market":
                bad.markets[0].pool-=1
                bad.markets[1].pool+=1
            if corrupt=="false reason": bad.journal[-1]=Journal(bad.sequence,0,"plug",5)
            if corrupt=="missing journal": bad.journal.clear()
            with self.subTest(corrupt=corrupt),self.assertRaises(Rejected):
                bad.audit()

    def test_cross_certificate_with_flat_claim(self):
        from fractions import Fraction
        from ledger import BPS, Account, Leg
        # Pure formula vectors use virtual signed allocations and an explicit
        # flat debt. Cash is shared once, with all values in quote subatoms.
        w=Ledger({0:85_000,1:2500,2:150,3:1})
        a=Account(cash=3000)
        w.accounts["p"]=a
        # One synthetic lot in this vector represents 1/SCALE base units.
        a.legs={0:Leg(100_000,Fraction(100_000)),1:Leg(-2*SCALE,Fraction(3000)),
                2:Leg(20*SCALE,Fraction(150)),3:Leg(trading=-10*SCALE)}
        allocations=[1500*SCALE,1000*SCALE,490*SCALE]
        for eth,sol,in_breach in ((2500,150,False),(3500,100,True)):
            w.markets[1].price,w.markets[2].price=eth,sol
            pieces=[]
            for mid,allocated in enumerate(allocations):
                l=a.legs[mid]
                m=w.markets[mid]
                k=l.entry-l.checkpoint-Fraction(allocated,l.lots)
                x=m.price*(1-Fraction(m.mm*(1 if l.lots>0 else -1),BPS))-m.index
                pieces.append(l.lots*(x-k))
            self.assertEqual(sum(pieces),w.health("p")[1])
            self.assertEqual(sum(pieces)<=0,in_breach)
            self.assertLessEqual(pieces[0],0)

    def test_fee_funding_and_rejection(self):
        w=Ledger({0:10*SCALE})
        for name in ("a","b"): w.apply("deposit",name,1)
        before=deepcopy(w.__dict__)
        with self.assertRaises(Rejected): w.apply("fill","a","b",0,1,10*SCALE,2)
        self.assertEqual(w.__dict__,before)
