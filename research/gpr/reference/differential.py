"""Emit exact expected values for matched, independently generated flat cohorts."""
from fractions import Fraction
import json
import random
from fixtures import Ledger, SCALE, account, trade, snapshot

rng = random.Random(732_011)
cases = []
for _ in range(64):
    sizes = [rng.randint(1, 4) for _ in range(rng.randint(2, 6))]
    opening = 30
    move = rng.randint(5, 40)
    gross = move * sum(sizes)
    capital = rng.randrange(3 * sum(sizes), gross)
    w = Ledger({1: opening * SCALE})
    account(w, "debtor", capital, 1)
    for n, lots in enumerate(sizes):
        who = f"c{n}"
        account(w, who, 20, 1)
        trade(w, who, "debtor", lots, opening)
    w.apply("mark", 1, (opening + move) * SCALE, 0)
    for n, lots in enumerate(sizes):
        trade(w, f"c{n}", "debtor", -lots, opening + move)
    w.apply("record_default", "debtor", 1)
    # Each creditor owns this fraction of physically collectible collateral by
    # matched quantity. Compute expected values directly from the original fills.
    entitlements = [Fraction(capital * SCALE * lots, sum(sizes)) for lots in sizes]
    cases.append(dict(snapshot=snapshot(w), payouts=[str(x) for x in entitlements]))
print(json.dumps(cases))
