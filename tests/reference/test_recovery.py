from copy import deepcopy
import unittest

from ledger import Ledger, Rejected, SCALE as S
from recovery import inspect_market
from test_cross_session import SessionLedger


def book(cash=80, cover=20, cap=100, ledger=Ledger):
    w = ledger({1: 100*S, 2: 200*S})
    w.apply("set_initial_insurance_limit", 1, cap)
    if cover:
        w.apply("insurance_top_up", 1, cover)
    for who, amount in (("short", cash), ("a", 100), ("b", 100)):
        w.apply("create_isolated", who, 1)
        w.apply("deposit", who, amount)
    for who in ("a", "b"):
        w.apply("fill", who, "short", 1, 1, 100*S, 0)
    w.apply("mark", 1, 150*S, 0)
    if cash < 100:
        w.apply("record_default", "short", 1)
    for who in ("a", "b"):
        w.apply("fill", who, "short", 1, -1, 150*S, 0)
    return w


def insurance():
    return [("reserve_insurance", 1, 1, "short", 20*S),
            ("writeoff_flat", 1, 1, "short"),
            ("settle_insurance", 1, 1, "short")]


class RecoveryContract(unittest.TestCase):
    def refuses(self, w, action):
        before = deepcopy(w.__dict__)
        with self.assertRaises(Rejected):
            w.apply_atomic(action)
        self.assertEqual(w.__dict__, before)
        w.audit()

    def test_liquidity_delay_is_distinct_from_default(self):
        w = book(100)
        r = inspect_market(w, 1)
        self.assertFalse(r.restricted)
        self.assertEqual((r.available_units, r.debt_units), (0, 100*S))
        self.refuses(w, [("record_default", "short", 1)])
        self.refuses(w, [("pay", "a", 1, 50, 50)])
        w.apply("collect", "short")
        w.apply_atomic([("pay", "a", 1, 50, 50), ("withdraw", "a", 50)])
        self.assertEqual(inspect_market(w, 1).available_units, 50*S)

    def test_balanced_lots_can_still_have_two_open_sides(self):
        w = book(100)
        w.apply("fill", "a", "b", 1, 1, 150*S, 0)
        r = inspect_market(w, 1)
        self.assertEqual((r.open_accounts, r.gross_lots), (2, 2))
        self.assertIn("exposure", r.blockers)

    def test_complete_insurance_and_payment_remain_separate(self):
        for cover, cap, free in ((19, 100, 19), (20, 100, 0), (21, 100, 1), (21, 20, 0)):
            with self.subTest(cover=cover, cap=cap):
                w = book(80, cover, cap)
                w.apply("collect", "short")
                w.apply("insurance_surplus", 1, 1000)
                before = inspect_market(w, 1)
                self.assertEqual((before.credit_units, before.available_units, before.debt_units),
                                 (100*S, 80*S, 20*S))
                if cover < 20:
                    self.refuses(w, insurance())
                else:
                    w.apply_atomic(insurance())
                r = inspect_market(w, 1)
                self.assertEqual(r.drawable_atoms, free)
                self.assertEqual(r.reconciled, cover >= 20)
                self.assertEqual(r.available_units, (100 if cover >= 20 else 80)*S)
                for who in ("a", "b"):
                    self.refuses(w, [("pay", who, 1, 50, 1)])
                w.apply("deposit", "outside", 10**6)
                w.apply("withdraw", "outside", 10**6)
                self.assertEqual(inspect_market(w, 1), r)

    def test_interrupted_or_repeated_insurance_never_creates_payment_authority(self):
        w = book()
        w.apply("collect", "short")
        reserve, write, settle = insurance()
        self.refuses(w, [reserve, settle])
        w.apply_atomic([reserve])
        r = inspect_market(w, 1)
        self.assertEqual(r.insurance_held_units, 20*S)
        self.assertFalse(r.reconciled)
        w.apply_atomic([write])
        self.assertIn("unresolved writeoff", inspect_market(w, 1).blockers)
        w.apply_atomic([settle])
        self.assertTrue(inspect_market(w, 1).reconciled)
        self.refuses(w, [settle])
        self.refuses(w, [("record_default", "short", 1)])

    def test_later_cross_collection_preserves_other_holds(self):
        w = SessionLedger({1: 100*S, 2: 100*S})
        w.apply("deposit", "maker", 1000)
        w.apply("create_isolated", "isolated", 1)
        for name in ("first", "second", "isolated"):
            w.apply("deposit", name, 11)
            w.apply("fill", name, "maker", 1, 1, 100*S, 2)
        w.apply("mark", 1, 80*S, 0)
        for who in ("first", "second"):
            w.apply("begin_cross", who, 1, 0)
        w.apply("record_default", "isolated", 1)
        for left, who in enumerate(("second", "first")):
            self.assertEqual(inspect_market(w, 1).cross_holds, 2-left)
            w.apply("deposit", who, 10)
            w.apply("collect_cross", who, 1, 0, 1)
        r = inspect_market(w, 1)
        self.assertEqual((r.cross_holds, r.isolated), (0, True))
        self.assertFalse(r.reconciled)
        self.assertFalse(inspect_market(w, 2).restricted)
    def test_recovery_map_includes_every_public_instruction_once(self):
        from pathlib import Path
        import re

        root = Path(__file__).resolve().parents[2]
        src = (root / "programs/clearing/src/lib.rs").read_text()
        handlers = re.findall(r"^    pub fn (\w+)\(", src, re.MULTILINE)
        inventory = (root / "docs/design/recovery.md").read_text().split("## Writer inventory")[1]
        names = [name for row in inventory.splitlines() if row.startswith("|")
                 for name in re.findall(r"`(\w+)`", row.split("|")[2])]
        self.assertTrue(handlers)
        self.assertCountEqual(names, handlers)
