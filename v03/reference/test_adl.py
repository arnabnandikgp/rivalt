"""Independent exact-notional vector for a guardian-authorized full isolated pair.

The scenario covers financial eligibility and accounting after authorization.
Emergency authorization, capacity evidence and on-chain settlement are P09 gates.
"""
from copy import deepcopy
from fractions import Fraction
import unittest

from ledger import Ledger, Rejected, SCALE, require


class AuthorizedPairLedger(Ledger):
    def _apply(self, op, args):
        if op != "authorized_full_pair":
            return super()._apply(op, args)
        mid, victim, opposite = args
        market = self.markets[mid]
        source, winner = self.accounts[victim], self.accounts[opposite]
        require(victim != opposite and source.isolated_market == winner.isolated_market == mid,
                "isolated pair required")
        require(not source.reserved and not winner.reserved, "occupied reservation")
        left, right = source.legs[mid], winner.legs[mid]
        require(left.lots and left.lots == -right.lots, "full opposite exposure required")
        # This vector exercises isolated trader cash. Committed-lane fractions have separate custody.
        require(victim not in self.lane_fractions and opposite not in self.lane_fractions, "trader cash only")
        equity = self.health(victim)[0]
        require(equity < 0 and right.claim(market) >= -equity, "bankrupt source and sufficient opposing profit")
        price = market.price - Fraction(equity, left.lots)
        quantity = abs(left.lots)
        notional = quantity * price
        require(1 <= price <= 10**15 and notional.denominator == 1, "unsupported notional")
        for leg in (left, right):
            leg.fill(-leg.lots, price, market.index)
            leg.net_realized()
        require(left.claim(market) == -source.cash*SCALE and self.health(opposite)[1] >= 0, "post-close equity")
        left.apply_payment(-source.cash)
        market.pool += source.cash
        source.cash = 0
        self.adl_event = dict(aggregate_notional=int(notional), closed_lots=quantity)


class FullPairNotional(unittest.TestCase):
    def world(self, side):
        w = AuthorizedPairLedger({1: 100*SCALE})
        w.markets[1].im, w.markets[1].mm = 30, 15
        for name, balance in (("distressed", 2), ("winner", 30)):
            w.apply("create_isolated", name, 1)
            w.apply("deposit", name, balance)
        w.apply("fill", "distressed", "winner", 1, 3*side, 100*SCALE, 2)
        return w

    def test_exact_full_pair_in_both_directions(self):
        for side in (1, -1):
            w = self.world(side)
            before = deepcopy(w.__dict__)
            with self.assertRaises(Rejected):
                w.apply("authorized_full_pair", 1, "distressed", "winner")
            self.assertEqual(before, w.__dict__)
            w.apply("mark", 1, (100-side)*SCALE, 0)
            self.assertEqual(w.health("distressed")[0], -2*SCALE)
            aggregate = (300-side)*SCALE
            before = deepcopy(w.__dict__)
            with self.assertRaises(Rejected):
                w.apply("fill", "distressed", "winner", 1, -3*side, Fraction(aggregate, 3), 2)
            self.assertEqual(before, w.__dict__)
            w.apply("authorized_full_pair", 1, "distressed", "winner")
            self.assertEqual(w.adl_event, dict(aggregate_notional=aggregate, closed_lots=3))
            self.assertEqual(w.accounts["distressed"].cash, 0)
            self.assertEqual(w.accounts["winner"].cash, 30)
            self.assertEqual(w.accounts["winner"].legs[1].trading, SCALE)
            self.assertEqual(w.totals()[1], (0, SCALE, SCALE, 0))
            self.assertEqual((w.vault, w.markets[1].fees, w.markets[1].insurance_vault), (32, 1, 0))
            with self.assertRaises(Rejected):
                w.apply("authorized_full_pair", 1, "distressed", "winner")
