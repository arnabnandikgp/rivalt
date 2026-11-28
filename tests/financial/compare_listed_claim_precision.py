"""Compare a live, solvent three-market book with the native exact settlement model."""
import json
import subprocess
import sys
from fractions import Fraction
from pathlib import Path

SCALE = 10**9
capture = json.loads(Path(sys.argv[1]).read_text())
book = capture["book"]
rows = book["rows"]
trader = capture["trader"]
index = int(capture["fundingIndex"])
assert 0 < 10 * index < SCALE
assert index == 750_000_000 * int(capture["seconds"]) // 3600

# Historical signed fills: long 1 BTC at 60002, short 10 ETH at 29998,
# long 10 SOL at 152. Only SOL accrued funding, and its maker is short.
debt = [2 * SCALE, 20 * SCALE, 20 * SCALE + 10 * index]
debt_total = sum(debt)
whole_collection = debt_total // SCALE
assert whole_collection == 42
expected_rate = Fraction(whole_collection * SCALE, debt_total)
trader_row, = [r for r in rows if r["id"] == trader]
assert list(map(int, trader_row["claims"])) == [-value for value in debt]
assert int(trader_row["cash"]) * SCALE > debt_total
for market, owed in enumerate(debt):
    nonzero = [int(row["claims"][market]) for row in rows if int(row["claims"][market])]
    assert sorted(nonzero) == [-owed, owed]
assert sum(int(amount) % SCALE != 0 for row in rows for amount in row["claims"]) == 2
assert all(int(m["pool"]) == 0 for m in book["markets"])
assert int(book["vault"]) == sum(int(row["cash"]) for row in rows) + sum(
    int(m["insurance"]) + int(m["fees"]) for m in book["markets"])

# The trader covers 42 whole atoms. Its frozen proportions determine each
# market's exact share. Each missing piece is less than an atom, so any
# fractional insurance draw clips to zero under the existing settlement rule.
model = subprocess.run(
    ["cargo", "run", "--quiet", "--locked", "--offline", "-p", "financial-core",
     "--features", "market-settlement-model", "--example", "market_settlement"],
    input=json.dumps(book) + "\n", text=True, capture_output=True, check=True)
plan = json.loads(model.stdout)
assert "error" not in plan, plan
assert list(map(Fraction, plan["rates"])) == [expected_rate] * len(debt)
assert list(map(int, plan["spent"])) == [0] * len(debt)
assert plan["left"] == [m["insurance"] for m in book["markets"]]
assert plan["fees"] == [m["fees"] for m in book["markets"]]
terminal = {row["id"]:row for row in plan["rows"]}
assert len(terminal) == len(rows)
for row in rows:
    result = terminal[row["id"]]
    cash = int(row["cash"])
    claims = [Fraction(int(amount), SCALE) for amount in row["claims"]]
    recovered = [max(0, claim) * expected_rate for claim in claims]
    collected = [max(0, -claim) * expected_rate for claim in claims]
    assert list(map(Fraction, result["own"])) == collected
    assert list(map(Fraction, result["recovered"])) == recovered
    assert not any(map(Fraction, result["forwarded"]))
    entitlement = cash + sum(recovered) - sum(collected)
    assert Fraction(result["entitlement"]) == entitlement
    assert abs(int(result["cash"]) - entitlement) < 1
assert sum(int(row["cash"]) for row in rows) == sum(int(row["cash"]) for row in terminal.values())
# Truncating the position claims before settlement would label all three
# markets fully paid and erase the proportional shortfall.
assert expected_rate < 1
print(f'{len(rows)} members, 2 fractional SOL claims, funding index {index}. '
      f'Native reference collected {whole_collection} atoms with exact recovery rate {expected_rate}.')
