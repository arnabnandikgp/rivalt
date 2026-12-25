"""Compare Rust shard updates against full account scans and the reachability oracle."""
from pathlib import Path
import subprocess
import unittest

from ledger import SCALE as S
from recovery import inspect_market
from test_recovery import book, insurance


class Differential(unittest.TestCase):
    def test_sharded_and_full_observation(self):
        commands, expected = [], []

        def start(shards):
            nonlocal rows, changes
            rows, changes = {}, 0
            commands.append(f"init {shards}")

        def change(key, command, fields):
            nonlocal changes
            previous = rows.pop(key, (0,)*7)
            if any(fields):
                rows[key] = fields
            changes += previous != fields
            commands.append(command)

        def replace(key, q=0, basis=0, index=0, trading=0, funding=0, fraction=0,
                    reserved=0, orders=0, cross=False):
            cmd = f"slot {key} {q} {basis} {index} {trading} {funding} {fraction} {reserved} {orders} {int(cross)}"
            net = trading+funding if not q else 0
            held = bool(orders or reserved)
            part = bool(fraction or net % S)
            dependent = bool(cross and (q or net or held or part))
            change(key, cmd, (int(q != 0), int(held), int(dependent), int(part), 0,
                              max(0, net), max(0, -net)))

        def check(report=None):
            commands.append("read")
            total = [sum(r[k] for r in rows.values()) for k in range(7)]
            if report is not None:
                self.assertEqual((total[0], total[5], total[6]),
                                 (report.open_accounts, report.credit_units, report.debt_units))
            expected.append(total+[changes])

        rows, changes = {}, 0
        for cover in (19, 20, 21):
            start(2)
            w = book(80, cover)
            for actions in ([], [("collect", "short")], insurance() if cover >= 20 else []):
                w.apply_atomic(actions)
                for key, name in enumerate(("short", "a", "b")):
                    leg = w.accounts[name].legs[1]
                    self.assertFalse(leg.lots)
                    replace(key, trading=leg.trading, funding=leg.funding)
                check(inspect_market(w, 1))

        # Structural fixtures exercise scale and churn separately from reachable trades.
        for size in (24, 25, 1_000, 10_000):
            for shards in (1, 8, 32):
                start(shards)
                for i in range(size):
                    q = (i % 3 - 1) if i % 5 == 0 else 0
                    replace(i, q, q*100*S, q*3, (i % 13 - 6)*S, i % 7,
                            i % 2, int(i % 17 == 0), int(i % 19 == 0), i % 23 == 0)
                check()
                # Resume after an interruption, converting groups to outstanding receipts.
                for i in range(0, size, 3):
                    change(i, f"receipt {i}", (0, 0, 0, 0, 1, 0, 0))
                check()
                for i in range(size):
                    if i % 2:
                        change(i, f"remove {i}", (0,)*7)
                    else:
                        replace(i, trading=(i+1)*S, funding=-S)
                check()
                for i in range(size):
                    change(i, f"remove {i}", (0,)*7)
                check()
                replace(0, trading=3*S)
                check()
                replace(0, trading=4*S, funding=-S)
                check()

        for features, quantum in (([], 1), (["--features", "unified"], 10**6)):
            result = subprocess.run(
                ["cargo", "run", "--quiet", "--locked", "-p", "rivalt-v03-core",
                 "--example", "obligation_replay", *features],
                input="\n".join(commands)+"\n", cwd=Path(__file__).resolve().parents[2],
                stdout=subprocess.PIPE, text=True, check=True)
            for i, (want, line) in enumerate(zip(expected, result.stdout.splitlines(), strict=True)):
                scaled = want[:5]+[want[5]*quantum, want[6]*quantum, want[7]]
                self.assertEqual(scaled, list(map(int, line.split())), i)
