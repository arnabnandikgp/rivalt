"""Replay identical FV07A histories against Lean, both Rust planners and the reference ledger."""

from collections import Counter
from copy import deepcopy
from itertools import permutations
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from ledger import Account, Leg, Rejected, SCALE
from recovery import RecoveryLedger, inspect_market

CAP = 10**15
UNIFIED = 10**12


def check(condition, message):
    if not condition:
        raise ValueError(message)


def opening(rows, fees, earmark, surplus):
    """Synthetic balanced flat checkpoint, then real ledger default and insurance actions."""
    w = RecoveryLedger({1: 100 * SCALE, 2: 200 * SCALE})
    total = sum(t + f for _, t, f in rows)
    for i, (cash, t, f) in enumerate(rows):
        name = str(i)
        w.accounts[name] = Account(cash=cash, isolated_market=1, owner=name,
                                   legs={1: Leg(trading=t * SCALE, funding=f * SCALE)})
    # One atom of the original loss is unfunded. Posted fees stay disjoint.
    w.accounts["source"] = Account(cash=total - 1, isolated_market=1, owner="source",
                                    legs={1: Leg(trading=-total * SCALE)})
    w.markets[1].fees = w.markets[1].lifetime_fees = fees
    w.vault = sum(a.cash for a in w.accounts.values()) + fees
    if w.vault:
        w.transfers.append((0, "deposit", "initial", w.vault))
    w.audit()
    if earmark:
        w.apply("recovery", 2, earmark)
    if surplus:
        w.apply("surplus", 1, surplus)
    w.apply("set_initial_insurance_limit", 1, 1)
    w.apply("insurance_top_up", 1, 1)
    w.apply("record_default", "source", 1)
    w.apply("collect", "source")
    w.apply_atomic([("reserve_insurance", 1, 1, "source", SCALE),
                    ("writeoff_flat", 1, 1, "source"),
                    ("settle_insurance", 1, 1, "source")])
    report = inspect_market(w, 1)
    check(report.reconciled and report.drawable_atoms == 0, "unreconciled fixture")
    return w


def books():
    # Preserve each beneficiary's identity as the order of requests changes.
    for order in permutations(range(3)):
        yield 2, [(3, 10, -3), (0, -2, 5), (5, 4, 13)], order, 0, 0, 0
    for shards in (1, 2, 4, 8, 16, 32):
        for size in (1, 5, 33):
            rng = random.Random(100 * shards + size)
            rows = []
            for _ in range(size):
                owing = rng.randint(1, 200)
                trading = rng.randint(-owing, 2 * owing)
                rows.append((rng.randint(0, 500), trading, owing - trading))
            order = list(range(size))
            rng.shuffle(order)
            yield shards, rows, order, 3, 7, 2
    yield 1, [(0, CAP, 0)], [0], 0, 0, 0


def history(shards, rows, order, fees, earmark, surplus, commands, expected, stats):
    w = opening(rows, fees, earmark, surplus)
    commands.append((0, shards, fees, earmark, w.vault, *(x for row in rows for x in row)))
    revisions = [1 + len(rows[k::shards]) for k in range(shards)]
    fixed = w.vault, w.markets[2].pool, w.markets[1].fees, list(w.journal), list(w.transfers)
    for target in order:
        _, trading, funding = rows[target]
        due = trading + funding
        half = due // 2
        for request, minimum in [(0, 0), (CAP+1, 0), (due+1, due+1), (1, 2),
                                  (half, 0), (CAP, 1), (1, 0)]:
            commands.append((1, target, request, minimum))
            name = str(target)
            prior = deepcopy(w.__dict__)
            cash = w.accounts[name].cash
            try:
                w.apply("pay_reconciled", name, name, 1, 1, 2, request, minimum)
            except Rejected:
                check(prior == w.__dict__, "refused payment changed ledger")
                stats["refused"] += 1
            else:
                revisions[target % shards] += 1
                check(w.accounts[name].cash > cash, "accepted zero payment")
                stats["accepted"] += 1
            w.audit()
            market = w.markets[1]
            check(fixed == (w.vault, w.markets[2].pool, market.fees, w.journal, w.transfers),
                  "changed custody, other pool, fees, external adjustments or transfers")
            check((market.restricted, market.default_epoch, market.policy_revision) == (True, 1, 2),
                  "changed pause")
            accounts = [w.accounts[str(i)] for i in range(len(rows))]
            net = [int(a.legs[1].claim(market)) // SCALE for a in accounts]
            for i, (a, original) in enumerate(zip(accounts, rows, strict=True)):
                check(a.cash + net[i] == sum(original), "beneficiary value changed")
            k = target % shards
            leg = accounts[target].legs[1]
            expected.append((accounts[target].cash - cash, accounts[target].cash, net[target],
                             market.pool, sum(a.cash for a in accounts), market.pool + earmark,
                             sum(net[k::shards]), sum(v > 0 for v in net[k::shards]),
                             leg.trading * UNIFIED // SCALE, leg.funding * UNIFIED // SCALE,
                             revisions[k]))
    check(w.markets[1].pool == 0 and not any(net), "unfinished history")
    return tuple(a.cash for a in accounts)


def main():
    commands, expected, stats, ends = [], [], Counter(), set()
    for number, book in enumerate(books(), 1):
        end = history(*book, commands, expected, stats)
        if number <= 6:
            ends.add(end)
    check(ends == {(10, 3, 22)}, "order-dependent result")
    data = "".join(" ".join(map(str, row)) + "\n" for row in commands)

    def run(cmd, directory):
        lines = subprocess.check_output(cmd.split(), cwd=directory, input=data, text=True)
        return [tuple(map(int, line.split())) for line in lines.splitlines()]

    subprocess.run(["lake", "build", "--wfail", "Rivalt"], cwd=ROOT / "formal", check=True)
    lean = run("lake env lean --run PaymentReplay.lean", ROOT / "formal")
    rust = run("cargo run --locked --quiet -p rivalt-v03-core --features unified "
               "--example formal_payment", ROOT)
    for i, (ref, spec, actual) in enumerate(zip(expected, lean, rust, strict=True), 1):
        check(ref[:10] == spec and ref == actual,
              f"Step {i}, reference {ref}, Lean {spec}, Rust {actual}")
    check(min(stats["accepted"], stats["refused"]) > 0, "missing outcome")
    print(f"{number} histories, {len(expected)} matched decisions, "
          f"{stats['accepted']} accepted and {stats['refused']} refused")


if __name__ == "__main__":
    main()
