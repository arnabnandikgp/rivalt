"""Compare the signed exposure-budget matrix to the independent byte model.

Feed JSON lines written by tests/rpc-contract/lean-budget-open.ts on stdin.
The invokes, bytes, errors and balances on the two banks are compared in TS.
"""
import csv
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from budget_open import project  # noqa: E402


def check(row, host):
    label = row["label"]
    assert row["base"] == 128 * row["rate"] and row["rate"] > 0, label
    error, post, calls = project(**{k: row[k] for k in
                                  ("program", "accounts", "ix", "pdas", "rate", "base")})
    assert row["error"] == error, (label, row["error"], error)
    assert row["calls"] == calls, (label, "attempted System calls")
    assert row["events"] == [], (label, "event")
    assert row["post"] == post, (label, "balances or bytes")
    expected = dict(accepted=error is None, called=bool(calls), post=[r["data"] for r in post],
                    events=[], funds=[int(r["lamports"]) for r in post], owners=[r["program"] for r in post])
    assert host == expected, (label, "Lean host")
    assert 0 < row["rust"] <= 1_400_000, label
    assert row["size"] <= 4_096 and row["keys"] <= 64, label
    assert 0 < row["lean"] <= 1_400_000, label


def main():
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    rows = [json.loads(x) for x in sys.stdin]
    labels = {x["label"] for x in rows}
    assert len(labels) == len(rows) == 124
    assert all(f"terms-{cap}-{stress}" in labels
               for cap in [0, 1, 10**15, 10**15 + 1, 2**64 - 1]
               for stress in [0, 1, 9999, 10000, 10001, 65535])
    assert all(f"size-{i}-{n}" in labels for i in [1, 2] for n in [1024, 4096, 10240])
    assert all(f"repeat-{i}-{j}" in labels for i in range(1, 5) for j in range(i))
    assert {"prefunded", "occupied", "prefunded-exact", "top-up", "top-up-late",
            "top-up-unit", "top-up-insufficient", "top-up-extra", "occupied-top-up",
            "payer-tiny-unchanged", "payer-tiny-drained", "payer-tiny-partial"} <= labels
    fields = ("program", "accounts", "ix", "pdas", "rate", "base")
    inputs = [dict({k: r[k] for k in fields}, height=1, time="0") for r in rows]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           Path(__file__).resolve().with_name("recovery_open_host.lean"), "budget"]
    host = subprocess.run(cmd, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    for row, line in zip(rows, host.stdout.splitlines(), strict=True):
        check(row, json.loads(line))
    accepted = sum(x["error"] is None for x in rows)
    peak = {k: max(x[k] for x in rows) for k in ("size", "keys", "rust", "lean")}
    calls = {n: sum(len(x["calls"]) == n for x in rows) for n in range(4)}
    here = Path(__file__).resolve().parent
    name = "initialize_exposure_budget"
    with (here / "handlers.tsv").open() as src:
        selector, = (r["selector"] for r in csv.DictReader(src, delimiter="\t")
                     if r["instruction"] == name)
    data = [name, selector, accepted, len(rows) - accepted, len(rows),
            *(peak[k] for k in ("lean", "rust", "size", "keys"))]
    if (here / "budget_open.tsv").read_text().splitlines()[1:] != ["\t".join(map(str, data))]:
        raise ValueError("Budget evidence changed")
    print(f"{len(rows)} paired, {accepted} committed, {len(rows)-accepted} refused. "
          f"System calls {calls}. Peaks {peak}")


if __name__ == "__main__":
    main()
