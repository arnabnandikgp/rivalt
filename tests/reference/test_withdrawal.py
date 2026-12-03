from copy import deepcopy
from fractions import Fraction
import unittest

from ledger import Ledger, Rejected, SCALE


class OrdinaryWithdrawal(unittest.TestCase):
    def test_open_loss_rebound_and_atomic_refusal(self):
        w = Ledger({0: 100 * SCALE})
        for who in ("long", "short"):
            w.apply("deposit", who, 30)
        w.apply("fill", "long", "short", 0, 1, 100 * SCALE, 0)
        w.apply("mark", 0, 95 * SCALE, 0)
        before = deepcopy(w.__dict__)
        with self.assertRaises(Rejected):
            w.apply("withdraw", "long", 16)
        self.assertEqual(before, w.__dict__)
        w.apply("withdraw", "long", 15)
        self.assertEqual(w.accounts["long"].legs[0].entry, 100 * SCALE)
        self.assertEqual(w.accounts["long"].cash, 15)
        self.assertEqual(w.markets[0].pool, 0)
        w.apply("mark", 0, 100 * SCALE, 0)
        self.assertEqual(w.withdrawable("long"), 5)
        w.apply("withdraw", "long", 5)

    def test_funding_is_collected_and_open_trading_basis_survives(self):
        w = Ledger({0: 100 * SCALE})
        for who in ("long", "short"):
            w.apply("deposit", who, 30)
        w.apply("fill", "long", "short", 0, 1, 100 * SCALE, 0)
        w.apply("mark", 0, 95 * SCALE, 2 * SCALE)
        w.apply("withdraw", "long", 13)
        self.assertEqual(w.accounts["long"].cash, 15)
        self.assertEqual(w.accounts["long"].legs[0].entry, Fraction(100 * SCALE))
        self.assertEqual(w.totals()[0], (0, 2 * SCALE, 2 * SCALE, 0))

    def test_open_fractional_funding_debt_goes_to_pool_and_separate_dust(self):
        w = Ledger({0: 100 * SCALE})
        for who in ("long", "short"):
            w.apply("deposit", who, 20)
        w.apply("fill", "long", "short", 0, 1, 100*SCALE, 0)
        w.apply("mark", 0, 100*SCALE, 400_000)
        before = deepcopy(w.__dict__)
        with self.assertRaises(Rejected):
            w.apply("withdraw", "long", 10)
        self.assertEqual(before, w.__dict__)
        self.assertEqual(w.withdrawable("long"), 9)
        w.apply("withdraw", "long", 9)
        a=w.accounts["long"]
        self.assertEqual((a.cash, a.legs[0].entry, a.legs[0].funding), (10,100*SCALE,0))
        self.assertEqual((w.markets[0].pool_fraction,w.markets[0].dust),(400_000,600_000))
        self.assertEqual(w.totals()[0],(0,400_000,400_000,0))
