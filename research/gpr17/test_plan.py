"""Static tests of the plan and synthetic decision boundaries. No financial runs."""

import itertools
import json
import unittest
from pathlib import Path
from fractions import Fraction

from matrix import ORDER, bundles, summary
from decision import evaluate, template, unique


def passing_example():
    # Synthetic sentinels for testing the selector, never evidence.
    d = template()
    d["frozen_protocol_sha256"] = d["review_sha256"] = "1" * 64
    for record in d["reports"].values():
        for arm in record:
            record[arm] = "2" * 64
    for key in ("common", "P", "G", "premium"):
        for field in d[key]:
            d[key][field] = 0
    for arm in "PG":
        d[arm].update(
            fairness_pairs=128,
            fairness_paths=6,
            peak_rate_ratio_bp=7500,
            fill_order_cu_bp=10500,
            cash_cu_bp=11000,
            goodput_bp=9500,
            latency_bp=11000,
            extra_retries_bp=100,
            gate_slots=16,
            reopen_slots=300,
            resume_slots=300,
            cleanup_slots=1800,
        )
    d["premium"].update(
        worst_large_median_reopen_bp=7500,
        worst_large_lifecycle_cu_bp=11000,
        worst_large_lifecycle_tx_bp=11000,
        additional_goodput_penalty_bp=200,
    )
    d["G"]["overlap_observed"] = 1
    return d


class PlanTests(unittest.TestCase):
    def test_rebound_inputs_from_prior_evidence(self):
        root = Path(__file__).resolve().parent
        prior = json.loads((root.parent / "gpr16/evidence/lifecycle.json").read_text())
        for bank in prior:
            if bank["mode"] == "control":
                continue
            row = next(x for x in bank["history"] if x["label"] == "rebound")
            short = next(p for p in row["positions"] if p["name"] == "D")
            price = Fraction(int(row["price"]), 10**6)
            index = Fraction(int(row["index"]), 10**12)
            held = int(row["awards"][row["slots"].index("D")])
            equity = int(short["cash"]) + int(short["q"]) * (price - index)
            equity += Fraction(
                sum(int(short[k]) for k in ["trading", "funding", "checkpoint"])
                - int(short["basis"]),
                10**12,
            )
            self.assertEqual(
                (equity, held, equity + held, price / 20),
                (-2, 18, 16, Fraction("3.950575")),
            )

    def test_independent_second_loss_budget(self):
        # Arithmetic anchors for the specification. No candidate ledger is executed.
        own_cash, pledged, debt = 10, 18, 12
        draw = max(0, debt - own_cash)
        self.assertEqual(pledged - draw, 16)
        budget = 12 + own_cash + draw + 10
        self.assertEqual(divmod(budget * 10**12, 3), (11333333333333, 1))

    def test_receipt_is_not_a_run(self):
        d = template()
        self.assertEqual(evaluate(d)["decision"], "INCOMPLETE")
        self.assertEqual(evaluate(d, close=True)["decision"], "RETAIN")

    def test_pin(self):
        self.assertEqual(
            summary(), json.loads(Path(__file__).with_name("manifest.json").read_text())
        )
        self.assertEqual(len(template()["reports"]), 1838)

    def test_counterbalance(self):
        for phase in ["normal", "native"]:
            rows = [r for r in bundles() if r.phase == phase]
            for _, group in itertools.groupby(rows, key=lambda r: (r.case, r.size)):
                self.assertEqual([r.order for r in group], ORDER)
        dev = {r.seed for r in bundles() if r.phase == "development"}
        decision = {r.seed for r in bundles() if r.phase == "decision"}
        self.assertFalse(dev & decision)
        self.assertEqual(len(decision), 64)

    def test_boundary_and_tie(self):
        d = passing_example()
        self.assertEqual(evaluate(d)["decision"], "GPR")
        d["premium"]["worst_large_median_reopen_bp"] += 1
        self.assertEqual(evaluate(d)["decision"], "EAGER")
        d["premium"]["worst_large_median_reopen_bp"] = None
        self.assertEqual(evaluate(d)["decision"], "EAGER")

    def test_safety_before_speed(self):
        d = passing_example()
        d["G"]["risk_or_projection_errors"] = 1
        self.assertEqual(evaluate(d)["decision"], "EAGER")
        d["P"]["peak_rate_ratio_bp"] = 7501
        self.assertEqual(evaluate(d)["decision"], "RETAIN")
        d["G"]["risk_or_projection_errors"] = 0
        self.assertEqual(evaluate(d)["decision"], "GPR")
        d["common"]["missing_or_changed_inputs"] = 1
        self.assertEqual(evaluate(d)["decision"], "RETAIN")

    def test_absence_is_never_a_win(self):
        d = passing_example()
        reports = d["reports"]["native/mixed_margin/10000/27000"]
        reports["P"] = None
        self.assertEqual(evaluate(d)["decision"], "INCOMPLETE")
        self.assertEqual(evaluate(d, close=True)["decision"], "RETAIN")
        del reports["P"]
        with self.assertRaises(ValueError):
            evaluate(d, close=True)

    def test_early_stop_needs_evidence(self):
        d = passing_example()
        d["P"]["reopen_slots"] = None
        self.assertEqual(evaluate(d, close=True)["decision"], "RETAIN")
        d["stopped_sha256"]["P"] = "3" * 64
        with self.assertRaises(ValueError):
            evaluate(d)
        d["P"]["financial_or_authority_errors"] = 1
        self.assertEqual(evaluate(d, close=True)["decision"], "GPR")
        d["G"]["overlap_observed"] = 0
        self.assertEqual(evaluate(d, close=True)["decision"], "RETAIN")

    def test_same_fairness_cases_required(self):
        d = passing_example()
        d["P"]["fairness_pairs"] = 150
        with self.assertRaises(ValueError):
            evaluate(d)

    def test_reject_malformed(self):
        with self.assertRaises(ValueError):
            json.loads('{"G":1,"G":0}', object_pairs_hook=unique)
        d = passing_example()
        d["G"]["fill_order_cu_bp"] = True
        with self.assertRaises(ValueError):
            evaluate(d)
        d["G"]["fill_order_cu_bp"] = 10000
        d["G"]["fairness_pairs"] = 1536
        with self.assertRaises(ValueError):
            evaluate(d)
        d = passing_example()
        d["manifest_sha256"] = "0" * 64
        with self.assertRaises(ValueError):
            evaluate(d)


if __name__ == "__main__":
    unittest.main()
