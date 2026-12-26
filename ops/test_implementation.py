"""Offline regression cases for the I07 evidence reader."""
from datetime import datetime, timezone
import json
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest

reader = runpy.run_path(str(Path(__file__).with_name("check-implementation.py")))


class CaptureTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def save(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data))

    def test_receipts_require_the_last_entry_and_match_the_summary(self):
        for name in ("", "risk-inputs", "reserves", "fills", "durable-orders", "funding"):
            stats = []
            for i in range(2):
                sig = f"{name}-{i}"
                stats.append(dict(signature=sig, version=1, error=None))
                self.save(Path(name) / f"transaction-{i}.json",
                          dict(transaction=dict(signatures=[sig]), version=1, meta=dict(err=None)))
            self.save(Path(name) / ("summary.json" if name else "custody.json"), dict(stats=stats))
            if name:
                self.save(Path(name) / "replay.json", dict(blocks=1))
        self.save("funding/keeper-restart.json", {"originals": 1, "events": 1, "from": 1, "to": 2})
        self.save("funding/svm.json", dict(marketObservations=[0]*10, checks=[]))
        self.save("funding/hourly.json", dict(outcomes=[0, 1], accepted=1, refused=1))
        read = reader["application"]
        self.assertEqual(read(self.root)["receipts"], 12)
        tail = self.root / "durable-orders/transaction-1.json"
        receipt = json.loads(tail.read_text())
        tail.unlink()
        with self.assertRaisesRegex(ValueError, "receipt manifest"):
            read(self.root)
        receipt["transaction"]["signatures"] = ["foreign"]
        self.save(tail, receipt)
        with self.assertRaisesRegex(ValueError, "disagrees with summary"):
            read(self.root)

    def test_each_wave_requires_its_own_finalized_fills(self):
        series, fills = [], {}
        for name, policy in reader["WAVES"]:
            sigs = [f"{name}-{i}" for i in range(8)]
            fills.update(dict.fromkeys(sigs, policy))
            series.append(dict(workload=name, samples=8, signatures=sigs, matched=dict(offered=8, missed=0)))
            self.save(f"fills/native/{name}.json", dict(rows=[dict(action="fill", signature=s) for s in sigs]))
        verify = reader["verify_waves"]
        verify(self.root, series, fills)
        last = series[-1]["signatures"][-1]
        for replacement in ({"foreign": 2}, {last: 1}):
            with self.assertRaisesRegex(ValueError, "finalized fill"):
                verify(self.root, series, {**{k: v for k, v in fills.items() if k != last}, **replacement})
        series[-1]["signatures"][-1] = series[-2]["signatures"][-1]
        with self.assertRaisesRegex(ValueError, "wave originals"):
            verify(self.root, series, fills)

    def test_minute_spacing_uses_actual_times_and_cycle_lengths(self):
        def point(start, ms=13_000):
            stamp = datetime.fromtimestamp((start+ms)/1000, timezone.utc)
            return dict(at=stamp.strftime("%Y-%m-%dT%H:%M:%S.%fZ"), free=2**32, skew=0, ms=ms)

        verify = reader["verify_timing"]
        result = dict(wallStart=0, wallEnd=134_000)
        valid = [point(0, 19_000), point(60_000), point(120_000)]
        verify(valid, result)
        verify(valid, None)
        for rows in ([point(0), point(5_000)], [point(0), point(60_000), point(90_000)],
                     [point(0), point(85_000), point(100_000)], [point(0), point(60_000), point(122_000)],
                     [point(0), {**point(60_000), "at": "invalid"}], [point(-500), point(60_000)]):
            with self.subTest(rows=rows), self.assertRaises(ValueError):
                verify(rows, result)


class VenueReviewTest(unittest.TestCase):
    """Check the compact public evidence independently of private run directories."""
    def setUp(self):
        root = Path(__file__).resolve().parent
        self.review = runpy.run_path(str(root / "venue-review.py"))
        docs = root.parent / "docs/verification"
        self.report = reader["get"](docs / "venue-followup.json")
        path = docs / "venue-qualification.json"
        self.baseline = reader["get"](path)
        self.assertEqual(self.report["baseline"], self.review["digest"](path))
        self.names = runpy.run_path(str(root / "qualify-venue.py"))["inventory"]()

    def test_summary(self):
        result = self.review["review"](self.baseline, self.names, self.report)
        self.assertEqual(result, self.report["numberedInventory"])
        self.assertFalse(self.report["releaseQualified"])
        self.assertFalse(self.report["rehearsal"]["completed24h"])
        self.assertEqual([self.report[k]["betterOutside"] for k in ("steady", "moving")], [5, 13])

    def test_incomplete_comparisons(self):
        from copy import deepcopy
        for path, value in [
            (("moving", "demand"), "different"),
            (("moving", "orders", "menu-8", 0, 2), 596),
            (("moving", "digest"), self.report["steady"]["digest"]),
            (("steady", "restart", "complete", "entries"), 42),
            (("steady", "scheduling", "waves", 1, "pairs"), 27),
            (("shock", "committedNames"), []),
            (("rehearsal", "elf"), self.report["shock"]["elf"]),
        ]:
            copy = deepcopy(self.report)
            ref = copy
            for key in path[:-1]:
                ref = ref[key]
            ref[path[-1]] = value
            with self.subTest(path=path), self.assertRaises(ValueError):
                self.review["review"](self.baseline, self.names, copy)


if __name__ == "__main__":
    unittest.main()
