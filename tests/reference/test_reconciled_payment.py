"""Settlement-only recovery. The release reference remains the control."""
from copy import deepcopy
import unittest

from ledger import Rejected, SCALE
from recovery import RecoveryLedger, inspect_market
from test_recovery import book, insurance


def fixture(cover=20):
    w = book(80, cover, 20, ledger=RecoveryLedger)
    w.apply("collect", "short")
    return w


def payment(who, requested=50, minimum=50, epoch=1, policy=2, signer=None):
    return ("pay_reconciled", signer or who, who, 1, epoch, policy, requested, minimum)


class ReconciledPayments(unittest.TestCase):
    def refuses(self, w, *actions):
        before = deepcopy(w.__dict__)
        with self.assertRaises(Rejected):
            w.apply_atomic(actions)
        self.assertEqual(before, w.__dict__)
        w.audit()

    def test_full_backing_allows_both_orders_without_risk_or_new_insurance(self):
        for first, last in (("a", "b"), ("b", "a")):
            w = fixture()
            self.refuses(w, payment(first))
            w.apply_atomic(insurance())
            start = inspect_market(w, 1)
            self.assertEqual((start.available_units, start.drawable_atoms), (100*SCALE, 0))
            before = w.vault
            self.refuses(w, ("pay", first, 1, 50, 50))
            for i, who in enumerate((first, last)):
                w.apply(*payment(who))
                after = inspect_market(w, 1)
                self.assertEqual((after.available_units, after.credit_units),
                                 ((1-i)*50*SCALE,)*2)
                self.assertEqual((after.epoch, after.policy), (1, 2))
                self.assertTrue(after.restricted)
                self.refuses(w, payment(who))
                self.refuses(w, ("fill", first, last, 1, 1, 150*SCALE, 0))
                w.apply("withdraw", who, 50)
                self.assertEqual(w.accounts[who].cash, 100)
                self.assertEqual(w.vault, before - 50*(1+i))
                self.assertEqual(w.gross_draws(1, 0), 20)
                w.audit()

    def test_prior_draw_partial_payment_and_late_failure(self):
        w = fixture()
        reserve, write, settle = insurance()
        for action in (reserve, write):
            w.apply(*action)
            self.refuses(w, payment("a"))
        w.apply(*settle)
        self.refuses(w, payment("a"), payment("b", policy=1))
        self.refuses(w, payment("a", epoch=2))
        self.refuses(w, payment("a", signer="b"))
        w.apply(*payment("a", 17, 17))
        self.assertEqual(inspect_market(w, 1).credit_units, 83*SCALE)
        self.refuses(w, payment("a", 50, 34))
        w.apply(*payment("b"))
        w.apply(*payment("a", 50, 33))
        self.assertEqual(w.markets[1].pool, 0)
        self.assertEqual(w.accounts["a"].cash, w.accounts["b"].cash)

    def test_neither_unallocated_tokens_nor_other_market_cash_close_the_gap(self):
        w = fixture(19)
        w.apply("insurance_surplus", 1, 1000)
        w.apply("deposit", "unrelated", 1000)
        self.refuses(w, *insurance())
        self.refuses(w, payment("b", 1, 1))
        w.apply("withdraw", "unrelated", 1000)
        self.assertEqual(inspect_market(w, 1).available_units, 80*SCALE)

    def test_delegate_can_fund_only_the_granting_owner_and_only_until_expiry(self):
        w = fixture()
        w.apply_atomic(insurance())
        w.apply("set_payment_delegate", "a", "a", "helper", w.time + 1)
        self.refuses(w, payment("b", signer="helper"))
        w.apply(*payment("a", 10, 0, signer="helper"))
        self.assertEqual(w.accounts["a"].cash, 110)
        self.assertNotIn("helper", w.accounts)
        w.apply("advance_clock", w.time + 1)
        self.refuses(w, payment("a", 40, 0, signer="helper"))
        w.apply(*payment("a", 40, 0))
        self.refuses(w, payment("a", 40, 0))
        self.assertEqual(w.accounts["a"].cash, 150)

    def test_differential_after_each_partial_payment(self):
        from pathlib import Path
        import subprocess

        base = fixture()
        base.apply_atomic(insurance())
        inputs, outputs = [], []
        for prefix in range(50):
            start = deepcopy(base)
            if prefix:
                start.apply(*payment("a", prefix, prefix))
            for index, who in enumerate(("a", "b"), 1):
                for requested, minimum in ((1, 1), (17, 17), (50, 50), (50, 0), (99, 1)):
                    w = deepcopy(start)
                    inputs.append(f"{prefix} {index} {requested} {minimum}")
                    available = 50 - (prefix if who == "a" else 0)
                    action = payment(who, requested, minimum)
                    if minimum > available:
                        self.refuses(w, action)
                    else:
                        w.apply(*action)
                    live = sum(w.accounts[k].legs[1].claim(w.markets[1]) > 0 for k in ("a", "b"))
                    outputs.append((w.accounts["a"].cash, w.accounts["b"].cash, w.markets[1].pool, live))

        for flags in ([], ["--features", "unified"]):
            actual = subprocess.run(
                ["cargo", "run", "--quiet", "--locked", "-p", "rivalt-v03-core",
                 "--example", "payment_replay", *flags],
                input="\n".join(inputs) + "\n", text=True, check=True, stdout=subprocess.PIPE,
                cwd=Path(__file__).resolve().parents[2])
            self.assertEqual(len(inputs), len(actual.stdout.splitlines()))
            for row, expected, got in zip(inputs, outputs, actual.stdout.splitlines()):
                self.assertEqual(tuple(map(int, got.split())), expected, row)
