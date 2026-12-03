"""Independent checks of the owner's atomic reversal policy and its funded fee."""
from fractions import Fraction
from unittest import TestCase
from ledger import Ledger, Leg, SCALE as S

class TestWeightedReversal(TestCase):
    def test_maker_order_does_not_choose_the_realized_claim(self):
        for order in [[("a",1,90*S),("b",1,110*S)],[("b",1,110*S),("a",1,90*S)]]:
            w=Ledger({0:100*S})
            for who in ("trader","original","a","b"):
                w.apply("deposit",who,200)
            w.apply("fill","trader","original",0,-1,100*S,0)
            w.apply("route","trader",0,order,2)
            trader=w.accounts["trader"].legs[0]
            self.assertEqual((trader.lots,trader.entry,trader.trading),(1,100*S,0))
            self.assertEqual(w.accounts["trader"].cash,199)
            self.assertEqual([w.accounts[name].legs[0].entry for name in ("a","b")],[90*S,110*S])
            self.assertEqual(w.totals()[0],(0,0,0,0))

    def test_fractional_close_and_residual_cost(self):
        leg=Leg()
        leg.fill(-1,1,0)
        leg.fill(3,Fraction(7,3),0)
        self.assertEqual((leg.lots,leg.entry,leg.trading),(2,2,-2))
        self.assertEqual(leg.trading-leg.entry*leg.lots,-6)

    def test_market_stress_changes_maker_admission_only(self):
        from ledger import Rejected
        for cash, bps, admit in [(11,200,False), (12,200,True), (14,200,True),
                                 (12,201,False), (13,201,True)]:
            w=Ledger({0:100*S})
            w.markets[0].maker_stress_bps=bps
            w.apply("deposit","taker",11)
            w.apply("deposit","maker",cash)
            if admit:
                w.apply("fill","taker","maker",0,1,100*S,2)
                self.assertEqual(w.health("maker")[1],(cash-5)*S)
            else:
                with self.assertRaises(Rejected):
                    w.apply("fill","taker","maker",0,1,100*S,2)
                self.assertFalse(w.accounts["maker"].legs)
