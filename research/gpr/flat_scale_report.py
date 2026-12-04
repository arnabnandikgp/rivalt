"""Summarize release-mode timings for the immutable, already prepared host census."""
import json
from pathlib import Path
from statistics import median
import sys


def report(paths):
    rows = {}
    for path in paths:
        log = path.read_text()
        if "1 passed; 0 failed" not in log:
            raise ValueError(f"Incomplete benchmark: {path}")
        seen = set()
        for line in log.splitlines():
            if not line.startswith("flat-census,"):
                continue
            n, pages, enroll, visit, allocate = map(int, line.split(",")[1:])
            assert n not in seen and pages == (n + 16) // 16
            seen.add(n)
            rows.setdefault(n, []).append([enroll, visit, allocate])
        assert seen == {100, 1000, 10000, 100000}
    return {
        "evidence": "in-process exact host census",
        "fixed_book": {"matched_lots_closed": 100000, "realized_face_units": 25000000,
                       "exclusive_reserve_units": 20000000, "verified_residual_debt_units": 5000000,
                       "additional_debtor_rows": 1},
        "microseconds_per_sample": ["registration_fixture_setup", "complete_scan", "calculate_and_audit_awards"],
        "populations": [
            {"creditors": n, "pages_of_at_most_16": (n + 16) // 16, "samples_us": samples,
             "median_us": [median(column) for column in zip(*samples)]}
            for n, samples in sorted(rows.items())
        ],
    }


if __name__ == "__main__":
    print(json.dumps(report([Path(p) for p in sys.argv[1:]]), indent=2))
