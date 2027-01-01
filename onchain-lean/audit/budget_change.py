"""Compare the signed exposure-budget revision matrix to the independent byte model.

Feed JSON lines written by tests/rpc-contract/lean-budget-change.ts on stdin.
The invokes, bytes, errors and balances on the two banks are compared in TS.
"""
import csv
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from budget_change import project  # noqa: E402


def check(row, host):
    label = row["label"]
    error, post = project(row["program"], row["accounts"], row["ix"], row["pdas"])
    assert row["error"] == error, (label, row["error"], error)
    assert row["calls"] == [], (label, "unexpected CPI")
    assert row["events"] == [], (label, "event")
    assert row["post"] == post, (label, "balances or bytes")
    expected = dict(accepted=error is None, post=[r["data"] for r in post], events=[],
                    funds=[int(r["lamports"]) for r in post], owners=[r["program"] for r in post])
    assert host == expected, (label, "Lean host")
    assert 0 < row["rust"] <= 1_400_000, label
    assert row["size"] <= 4_096 and row["keys"] <= 64, label
    assert 0 < row["lean"] <= 1_400_000, label


def main():
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    rows = [json.loads(x) for x in sys.stdin]
    labels = {x["label"] for x in rows}
    assert len(labels) == len(rows) == 166
    hi = 2**64 - 1
    assert all(f"terms-{held}-{cap}-{stress}" in labels
               for held in [0, 2, hi] for cap in [0, 1, 2, 3, hi - 1, hi]
               for stress in [0, 10000, 10001, 65535])
    assert all(f"revision-{r}-{s}" in labels
               for r in [0, 1, hi - 1, hi] for s in [0, 1, hi - 1, hi])
    assert all(f"size-{i}-{n}" in labels for i in [1, 2, 3] for n in [1024, 10240])
    assert all(f"repeat-{i}-{j}" in labels for i in range(1, 4) for j in range(i))
    assert {"future", "stale", "stale-and-overflow", "too-small-and-overflow",
            "invalid-stress-and-overflow", "increase", "no-change", "high-id", "zero-id",
            "bad-binding-and-truncated", "truncated-and-extra", "extra-pair-3"} <= labels
    fields = ("program", "accounts", "ix", "pdas")
    inputs = [{k: r[k] for k in fields} for r in rows]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           Path(__file__).resolve().with_name("budget_change_host.lean")]
    host = subprocess.run(cmd, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    for row, line in zip(rows, host.stdout.splitlines(), strict=True):
        check(row, json.loads(line))
    accepted = sum(x["error"] is None for x in rows)
    peak = {k: max(x[k] for x in rows) for k in ("size", "keys", "rust", "lean")}
    here = Path(__file__).resolve().parent
    name = "configure_exposure_budget"
    with (here / "handlers.tsv").open() as src:
        selector, = (r["selector"] for r in csv.DictReader(src, delimiter="\t")
                     if r["instruction"] == name)
    data = [name, selector, accepted, len(rows) - accepted, len(rows),
            *(peak[k] for k in ("lean", "rust", "size", "keys"))]
    if (here / "budget_change.tsv").read_text().splitlines()[1:] != ["\t".join(map(str, data))]:
        raise ValueError("Budget revision evidence changed")
    print(f"{len(rows)} paired, {accepted} committed, {len(rows)-accepted} refused. "
          f"Peaks {peak}")


if __name__ == "__main__":
    main()
