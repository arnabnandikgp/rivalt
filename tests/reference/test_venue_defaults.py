"""VQ02 host-only grid around both independently binding insurance limits."""
from copy import deepcopy
import unittest

from ledger import SCALE, Rejected
from recovery import RecoveryLedger, inspect_market
from test_reconciled_payment import payment
from test_recovery import book, insurance


class DefaultBoundaries(unittest.TestCase):
    def unchanged(self, w, *actions):
        before = deepcopy(w.__dict__)
        with self.assertRaises(Rejected):
            w.apply_atomic(actions)
        self.assertEqual(before, w.__dict__)
        w.audit()

    def test_physical_reserve_and_draw_limit_both_bind(self):
        refused = backed = paths = 0
        for debt in (1, 2, 19, 20, 21, 40, 50, 80):
            for cover in (debt-1, debt, debt+1):
                for budget in (debt-1, debt, debt+1):
                    with self.subTest(debt=debt, cover=cover, budget=budget):
                        w = book(100-debt, cover, budget, ledger=RecoveryLedger)
                        w.apply("collect", "short")
                        self.assertEqual(w.markets[1].pool, 100-debt)
                        for who in "ab":
                            # Even a single atom is unavailable before reconciliation.
                            self.unchanged(w, payment(who, 1, 1))
                        reserve = ("reserve_insurance", 1, 1, "short", debt*SCALE)
                        actions = [reserve, *insurance()[1:]]
                        if min(cover, budget) < debt:
                            self.unchanged(w, *actions)
                            self.assertEqual(w.gross_draws(1, 0), 0)
                            refused += 1
                            continue
                        w.apply_atomic(actions)
                        self.assertEqual(w.gross_draws(1, 0), debt)
                        self.assertEqual(w.markets[1].pool, 100)
                        backed += 1
                        for first, second in ("ab", "ba"):
                            for part in (1, 17, 49):
                                trial = deepcopy(w)
                                trial.apply(*payment(first, part, part))
                                self.assertEqual(trial.markets[1].pool, 100-part)
                                self.unchanged(trial, payment(second), payment(first, 50, 51-part))
                                trial.apply(*payment(second))
                                trial.apply(*payment(first, 50-part, 50-part))
                                for who in "ab":
                                    trial.apply("withdraw", who, 50)
                                    self.assertEqual(trial.accounts[who].cash, 100)
                                self.assertEqual(trial.vault, w.vault-100)
                                self.assertEqual(trial.markets[1].pool, 0)
                                self.assertTrue(inspect_market(trial, 1).restricted)
                                trial.audit()
                                paths += 1
        self.assertEqual((refused, backed, paths), (40, 32, 192))
