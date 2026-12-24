"""Apply predeclared rules to a reviewed evidence index. Does not validate raw runs."""

import argparse
import json
import re
from pathlib import Path

from matrix import bundles, summary

# Ratios in basis points of comparator. All bounds inclusive.
COMMON = {
    "replay_or_protocol_errors": (0, 0),
    "missing_or_changed_inputs": (0, 0),
    "contaminated_decision_cases": (0, 0),
}
RULES = {
    "financial_or_authority_errors": (0, 0),
    "unfunded_maintenance_or_extra_defaults": (0, 0),
    "risk_or_projection_errors": (0, 0),
    "coverage_or_progress_errors": (0, 0),
    "unbounded_state_or_uncovered_writers": (0, 0),
    "lost_normal_actions_or_new_lane_conflicts": (0, 0),
    "extra_healthy_lots_on_matched_cuts": (0, 0),
    "loss_or_hedge_guard_failures": (0, 0),
    "fairness_pairs": (128, 1536),
    "fairness_paths": (6, 12),
    "peak_rate_ratio_bp": (0, 7500),
    "fill_order_cu_bp": (1, 10500),
    "cash_cu_bp": (1, 11000),
    "goodput_bp": (9500, None),
    "latency_bp": (1, 11000),
    "extra_retries_bp": (0, 100),
    "gate_slots": (0, 16),
    "reopen_slots": (1, 300),
    "resume_slots": (1, 300),
    "cleanup_slots": (1, 1800),
    "overdue_history_slots": (0, 0),
}
PREMIUM = {
    "worst_large_median_reopen_bp": (1, 7500),
    "worst_large_lifecycle_cu_bp": (1, 11000),
    "worst_large_lifecycle_tx_bp": (1, 11000),
    "additional_goodput_penalty_bp": (0, 200),
    "economic_differences_on_equivalent_cuts": (0, 0),
}


G_RULES = {**RULES, "overlap_observed": (1, 1)}
HARD = {key for key, bounds in RULES.items() if bounds == (0, 0)}


def template():
    return {
        "manifest_sha256": summary()["manifest_sha256"],
        "frozen_protocol_sha256": None,
        "review_sha256": None,
        "stopped_sha256": {"P": None, "G": None},
        "reports": {row.id: dict.fromkeys(row.order) for row in bundles()},
        "common": dict.fromkeys(COMMON),
        "P": dict.fromkeys(RULES),
        "G": dict.fromkeys(G_RULES),
        "premium": dict.fromkeys(PREMIUM),
    }


def unique(pairs):
    values = dict(pairs)
    if len(values) != len(pairs):
        raise ValueError("duplicate JSON field")
    return values


def validate(data):
    schema = template()
    if not isinstance(data, dict) or data.keys() != schema.keys():
        raise ValueError("wrong top-level fields")
    if data["manifest_sha256"] != schema["manifest_sha256"]:
        raise ValueError("wrong manifest")
    missing = 0

    def absent(value):
        if value is None:
            return 1
        if (
            not isinstance(value, str)
            or not re.fullmatch("[a-f0-9]{64}", value)
            or value == "0" * 64
        ):
            raise ValueError("invalid report digest")
        return 0

    for key in ["frozen_protocol_sha256", "review_sha256"]:
        missing += absent(data[key])
    for key in ["reports", "common", "P", "G", "premium", "stopped_sha256"]:
        if not isinstance(data[key], dict) or data[key].keys() != schema[key].keys():
            raise ValueError(f"wrong fields for {key}")
    for case, reports in data["reports"].items():
        if (
            not isinstance(reports, dict)
            or reports.keys() != schema["reports"][case].keys()
        ):
            raise ValueError(f"wrong arm set for {case}")
        missing += sum(absent(value) for value in reports.values())
    # Only a separately reviewed, reproduced hard failure can retire an arm early.
    stopped = set()
    for key, digest in data["stopped_sha256"].items():
        if digest is not None:
            absent(digest)
            if not any(type(data[key][k]) is int and data[key][k] > 0 for k in HARD):
                raise ValueError("stopped arm needs a recorded hard failure")
            stopped.add(key)
    for key in ["common", "P", "G", "premium"]:
        for field, value in data[key].items():
            if value is None:
                if key != "premium" and key not in stopped:
                    missing += 1
            elif type(value) is not int or value < 0:
                raise ValueError(f"expected nonnegative integer for {key}.{field}")
    for arm in ["P", "G"]:
        paths = data[arm]["fairness_paths"]
        pairs = data[arm]["fairness_pairs"]
        if (
            pairs is not None
            and paths is not None
            and not (paths <= pairs <= 128 * paths)
        ):
            raise ValueError(f"{arm} sample count inconsistent with family count")
    if not stopped:
        for key in ["fairness_pairs", "fairness_paths"]:
            left, right = data["P"][key], data["G"][key]
            if None not in (left, right) and left != right:
                raise ValueError("inconsistent paired economic sample")
    return missing


def failures(values, limits):
    return [
        k
        for k, (lo, hi) in limits.items()
        if values[k] is None or values[k] < lo or (hi is not None and values[k] > hi)
    ]


def evaluate(data, close=False):
    missing = validate(data)
    if missing:
        return {"decision": "RETAIN" if close else "INCOMPLETE", "missing": missing}
    common = failures(data["common"], COMMON)
    p = failures(data["P"], RULES)
    g = failures(data["G"], G_RULES)
    premium = failures(data["premium"], PREMIUM)
    if common or (p and g):
        choice = "RETAIN"
    elif g:
        choice = "EAGER"
    elif p:
        choice = "GPR"
    elif premium:
        choice = "EAGER"
    else:
        choice = "GPR"
    return {
        "decision": choice,
        "common_failures": common,
        "P_failures": [k for k in p if data["P"][k] is not None],
        "G_failures": [k for k in g if data["G"][k] is not None],
        "G_advantage_unmet": premium if not (common or p or g) else None,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path, nargs="?")
    parser.add_argument(
        "--close",
        action="store_true",
        help="record incomplete evidence as no commitment",
    )
    args = parser.parse_args()
    if args.file is None:
        if args.close:
            parser.error("provide a reviewed scorecard to close")
        result = template()
    else:
        data = json.loads(args.file.read_text(), object_pairs_hook=unique)
        result = evaluate(data, args.close)
    print(json.dumps(result, indent=2))
