"""Regression tests for the qualification gate itself. No validator required."""
from copy import deepcopy
from pathlib import Path
import runpy
import unittest

from venue import Book, U, cross

runner = runpy.run_path(str(Path(__file__).resolve().parents[2] / "ops/qualify-venue.py"))


class VenueTests(unittest.TestCase):
    def test_coverage_separates_setup_rollback_and_measured_work(self):
        cases = {**runner["APPLICATION"], **dict.fromkeys(runner["PRIVATE"], "local-recovery")}
        runs = {name: {"profile": profile, "clearing": profile, "receiptDigest": name, "terminal": {"pool": 0},
                       "instructions": {"deposit": [1, 0, 0, 0], "withdraw": [0, 1, 1, 1]}}
                for name, profile in cases.items()}
        report = runner["aggregate"](runs, runner["inventory"]())
        self.assertEqual(report["committedNames"], 1)
        self.assertIn("withdraw", report["noCommit"])
        self.assertFalse(report["measuredNames"])
        runs["reverse"]["terminal"]["pool"] = 1
        with self.assertRaisesRegex(ValueError, "order dependence"):
            runner["aggregate"](runs, runner["inventory"]())
        runs["reverse"]["terminal"]["pool"] = 0
        runs["receipt"]["clearing"] = "different"
        with self.assertRaises(ValueError):
            runner["aggregate"](runs, runner["inventory"]())
        del runs["receipt"]
        with self.assertRaises(ValueError):
            runner["aggregate"](runs, runner["inventory"]())

    def test_ordered_cash_cannot_be_reused(self):
        rows = [dict(market=m, atoms=a, credit=a*U, debt=d*U, dust=0, cash=c, id="same", step=1)
                for m, a, d, c in [(10, 50, 0, 10), (11, 10, 40, 0)]]
        cross(rows)
        for changed in [rows[::-1], rows[:1], [rows[0], dict(rows[1], id="next")],
                        [rows[0], dict(rows[1], atoms=50, credit=50*U, debt=0)]]:
            with self.assertRaises(ValueError):
                cross(changed)

    def test_offsetting_misallocations_are_visible(self):
        book = Book([201, 201], 1)
        flat = dict(q=0, basis=0, trading=0, funding=0, checkpoint=0, cash=201, orders=0, reservations=0)
        before = dict(label="initial", ledger=dict(activeAtoms=402, feeAtoms=0, settlementAtoms=0),
                      positions=[flat.copy(), flat.copy()], balances=[409, 1, 0], shard=dict(poolSubatoms=0, dustSubatoms=0),
                      status=0, epoch=0, pending=0, fees=0, journal=None, progress=None)
        book.check(before, before)
        for field, delta in [("cash", 1), ("q", 1), ("trading", U), ("funding", 1)]:
            changed = deepcopy(before)
            changed["positions"][0][field] += delta
            changed["positions"][1][field] -= delta
            with self.assertRaises(ValueError):
                book.check(changed, before)
        for key, value in [("balances", [408, 1, 1]), ("ledger", dict(before["ledger"], feeAtoms=1, activeAtoms=401)),
                           ("shard", dict(before["shard"], dustSubatoms=1)), ("status", 1)]:
            with self.assertRaises(ValueError):
                book.check(dict(before, **{key: value}), before)
