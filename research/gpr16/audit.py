"""Independent transition oracle. P01 uses millionths, the SBF uses trillionths."""

from collections import Counter
from pathlib import Path
import json
import sys

if not __debug__:
    raise RuntimeError("Run with Python assertions enabled")

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parents[1] / "tests/reference"))
from ledger import Leg, Market, SCALE

FINE = 10**6
UNIT = SCALE * FINE
NAMES = "ABCDRM"
control_steps = "start open insured secondPair hold1 cut1".split()
tail_steps = "depositA depositC reserved cancelled competitor resume uncovered funding rebound hold2 cut2".split()
finish_steps = "paidR paidD receiverShort flat paidC paidR".split()


class Oracle:
    def __init__(self, mode):
        self.m = Market(100000 * SCALE)
        self.mode = mode
        self.cash = dict(zip(NAMES, [13, 17, 11, 11, 30, 45]))
        self.legs = {k: Leg() for k in NAMES}
        self.reserve = Counter()
        self.orders = Counter()
        self.gen = Counter({k: 1 for k in NAMES})
        self.seq = self.gen.copy()
        self.loss = self.impairment = self.insured_writeoff = 0
        self.fees = self.competitor = self.extra = 0
        self.hold = self.epoch = self.index_epoch = 0
        self.insurance = 1
        self.cuts = []
        self.due = []

    def trade(self, k, q):
        p = self.legs[k]
        initial = p.lots
        p.fill(q, self.m.price, self.m.index)
        if initial and initial * p.lots <= 0:
            self.gen[k] += 1
        self.seq[k] += 1

    def relay(self, buyer, seller, price):
        self.m.price = price * SCALE
        for k, q in [(buyer, 1), (seller, -1)]:
            self.trade(k, q)
            self.trade("M", -q)
            self.cash[k] -= 1
            self.fees += 1

    def claim(self, k):
        return self.legs[k].claim(self.m)

    def due_now(self, k):
        q = self.legs[k].lots
        return (
            q != 0
            and 20 * (self.cash[k] * SCALE + self.claim(k)) <= abs(q) * self.m.price
        )

    def takeover(self, k):
        assert self.due_now(k)
        debt = -self.claim(k)
        spent = min(debt, self.cash[k] * SCALE)
        draw = debt - spent
        assert spent % SCALE == draw % SCALE == 0 and draw <= self.insurance * SCALE
        self.insured_writeoff += (debt - spent) // SCALE
        self.insurance -= draw // SCALE
        self.cash[k] -= spent // SCALE
        self.m.pool += debt // SCALE
        q = self.legs[k].lots
        self.trade("R", q)
        self.trade(k, -q)
        self.legs[k].apply_payment(-debt // SCALE)

    def resolve(self, debtor, opposite):
        # Close at the mark and reopen remaining quantities, using average-entry
        # fills on a temporary ledger. No SBF exposure or award data is an input.
        quantities = {k: p.lots for k, p in self.legs.items()}
        assert (
            quantities[opposite] == -quantities[debtor] != 0
            and self.claim(opposite) > 0
        )
        face = {}
        prior = self.reserve.copy()
        gross = available = 0
        if self.mode == "control":
            # The release offsets the deficit entirely against B at basis minus A's cash.
            self.m.price = self.legs[debtor].entry - self.cash[debtor] * SCALE
            self.trade(debtor, -quantities[debtor])
            self.trade(opposite, -quantities[opposite])
            self.legs[debtor].apply_payment(-self.cash[debtor])
            self.m.pool += self.cash[debtor]
            self.cash[debtor] = 0
            self.m.price = 67 * SCALE
            return
        for k, q in quantities.items():
            p = self.legs[k]
            if not q:
                continue
            p.fill(-q, self.m.price, self.m.index)
            value = p.trading + p.funding
            assert value % SCALE == 0 and not p.lots
            n = value // SCALE
            if n > 0:
                face[k] = n
                gross += n
            else:
                paid = min(-n, self.cash[k])
                self.cash[k] -= paid
                self.m.pool += paid
                if paid < -n:
                    assert k == debtor
                    self.loss += -n - paid
            self.legs[k] = Leg()
            if k not in (debtor, opposite):
                self.legs[k].fill(q, self.m.price, self.m.index)
                assert not self.due_now(k)
            else:
                self.gen[k] += 1
            self.seq[k] += 1
        available = self.m.pool
        assert 0 <= available <= gross
        for k, x in face.items():
            self.reserve[k] += x * available // gross
        granted = sum(self.reserve.values()) - sum(prior.values())
        self.impairment += gross - granted
        assert granted == available  # These two cases have no rounding residue.
        self.cuts.append(
            dict(
                face=face, budget=available, prior=dict(prior), total=dict(self.reserve)
            )
        )
        self.m.pool = 0
        self.hold = 0

    def apply(self, op):
        if op == "start":
            pass
        elif op == "open":
            self.relay("C", "B", 100)
        elif op == "insured":
            self.m.price = 89 * SCALE
            self.takeover("C")
        elif op == "secondPair":
            self.relay("A", "D", 89)
        elif op.startswith("hold"):
            if op == "hold1":
                self.m.price = 67 * SCALE
            self.hold = 1
            self.epoch += 1
        elif op == "cut1":
            self.resolve("A", "B")
        elif op == "cut2":
            self.resolve("D", "R")
        elif op.startswith("deposit"):
            k = op[-1]
            n = {"A": 19, "C": 21}[k]
            self.extra += n
            self.cash[k] += n
        elif op in ("reserved", "cancelled"):
            self.orders["C"] = (67 + 9) // 10 + 1 if op == "reserved" else 0
            self.seq["C"] += 1
        elif op == "competitor":
            self.competitor = 45
        elif op == "resume":
            self.relay("C", "A", 67)
        elif op == "uncovered":
            self.m.price = 69 * SCALE
            self.index_epoch += 1
        elif op == "funding":
            self.index_epoch += 1
            self.m.price = 69 * SCALE
            # Hourly premium (76/69 - 1)/8 exceeds the configured 100 bp cap.
            assert (76 - 69) * 100 > 69 * 8
            self.m.index = self.m.price // 100 // 60
        elif op == "rebound":
            self.m.price = 79 * SCALE + 11500
            self.due = [k for k in NAMES if self.due_now(k)]
            assert self.due == ["D"] and self.reserve["D"] == 18
        elif op == "receiverShort":
            self.m.price = 85 * SCALE + 11500
            self.takeover("A")
        elif op == "flat":
            self.m.price = 59 * SCALE + 11500
            self.takeover("C")
        elif op.startswith("paid"):
            k = op[-1]
            assert self.legs[k].lots == 0
            self.cash[k] += self.reserve.pop(k, 0)
            amount = self.claim(k) // SCALE
            if amount:
                self.legs[k].apply_payment(amount)
                self.cash[k] += amount
                self.m.pool -= amount
            self.seq[k] += 1
        else:
            raise ValueError(op)

    def check(self, x):
        op = x["label"]
        self.apply(op)
        expected = dict(
            price=self.m.price,
            index=self.m.index * FINE,
            hold=self.hold,
            generation=self.epoch,
            pool=self.m.pool * UNIT,
            dust=0,
            insurance=self.insurance,
            drawn=1 - self.insurance,
            pending=self.fees,
            loss=self.loss,
            impairment=self.impairment,
            epoch=self.index_epoch,
            competingCash=self.competitor,
        )
        for k, n in expected.items():
            assert int(x.get(k, 0)) == n, (op, k, x.get(k), n)
        if self.mode != "control":
            enrolled = {"start": "", "open": "CMB", "insured": "CMBR"}.get(op, "CMBRAD")
            assert x["slots"] == list(enrolled.ljust(8, "-"))
            assert len(x["awards"]) == 8
            assert sum(int(n) for n in x["awards"]) == sum(self.reserve.values())
            for k, n in zip(x["slots"], x["awards"]):
                assert int(n) == self.reserve[k], (op, k, n, self.reserve)
        assert sum(p.lots for p in self.legs.values()) == 0
        # Law III. Prior sealed rights are included once on each side.
        # Reconstruct X from the four named operations, independently of T and S.
        T = sum(self.claim(k) for k in NAMES) + sum(self.reserve.values()) * SCALE
        S = int(x["settled"]) * SCALE
        X = (
            int(x["drawn"]) - self.insured_writeoff - self.loss + self.impairment
        ) * SCALE
        assert T - S + X == 0, (op, T, S, X)
        assert X == 0  # Complete funding or equal impairment in this fixture.
        assert self.m.pool >= 0
        assert int(x["settled"]) == self.m.pool + sum(self.reserve.values())
        # The other markets in the fixture hold 301,300 active atoms.
        # These six actors began with 127, plus 7 unallocated in the vault.
        assert (
            int(x["active"]) - self.fees
            == 301300 + sum(self.cash.values()) + self.competitor
        ), (op, x["active"], sum(self.cash.values()))
        assert (
            int(x["fees"]) == 0
            and int(x["vault"])
            == 301434 + self.extra + self.competitor + 1 - self.insurance
        )
        assert int(x["vault"]) == int(x["active"]) + int(x["settled"]) + 7
        cells = {}
        assert "".join(r["name"] for r in x["positions"]) == NAMES
        for r in x["positions"]:
            k = r["name"]
            p = self.legs[k]
            q = p.lots
            basis = p.lots * p.entry * FINE
            data = dict(
                cash=self.cash[k],
                q=q,
                basis=basis,
                trading=p.trading * FINE,
                funding=p.funding * FINE,
                checkpoint=p.checkpoint * q * FINE,
                reserved=self.orders[k],
                idx=2 if self.orders[k] else int(q != 0),
                free=0,
                gen=self.gen[k],
                seq=self.seq[k],
            )
            for field, n in data.items():
                assert int(r[field]) == n, (op, k, field, r[field], n)
            if not q:
                continue
            key = (
                basis
                - p.trading * FINE
                - p.funding * FINE
                - p.checkpoint * q * FINE
                - self.cash[k] * UNIT
            )
            tick = int(key // (q * 4 * UNIT))
            side = int(q < 0)
            assert [r["side"], r["offset"]] == [side, tick], (op, k, tick)
            cell = cells.setdefault(
                (side, tick), [tick, 0, int(r["tickGen"]), 0, 0, 0, 0]
            )
            assert cell[2] == int(r["tickGen"]) > 0
            cell[1] += 1
            cell[3] += q
            cell[4] += key
            cell[5] += self.cash[k] * UNIT
            cell[6] += self.cash[k]
        for side in range(2):
            assert [[int(n) for n in c] for c in x["tickPages"][side]] == [
                v for (s, _), v in sorted(cells.items()) if s == side
            ], (op, side, cells, x["tickPages"])


def replay(d, discovery=None):
    mode = d["mode"]
    model = Oracle(mode)
    steps = control_steps.copy()
    if mode != "control":
        if mode == "eager":
            steps += ["paidB"]
        steps += tail_steps
        if mode == "candidate":
            steps += ["paidB"]
        steps += finish_steps
    assert steps == [x["label"] for x in d["history"]]
    for i, x in enumerate(d["history"]):
        model.check(x)
        if discovery is not None:
            row = discovery[i]
            active = [k for k in NAMES if model.legs[k].lots]
            assert row["label"] == x["label"] and row["active"] == len(active)
            assert row["candidates"] == sorted(
                k for k in active if model.hold or model.due_now(k)
            )
    if mode != "control":
        assert model.loss == 12 and not model.reserve and model.m.pool == 0
        assert all(p == Leg() for p in model.legs.values())
    return dict(
        cuts=model.cuts, balances=model.cash, discovery=model.due, checks=len(steps)
    )


def verify(evidence):
    data = json.loads((evidence / "lifecycle.json").read_text())
    results = json.loads((evidence / "results.json").read_text())
    assert [d["mode"] for d in data] == ["control", "eager", "candidate"]
    control, early, later = [d["history"] for d in data]
    assert early[-1] == later[-1] and early[:6] == later[:6]
    for x, y in zip(control[:5], early[:5]):
        assert {**x, "slots": y["slots"], "awards": y["awards"]} == y
    assert len({s["genesis"] for s in results.values()}) == 3
    assert results["candidate"]["artifacts"] == results["eager"]["artifacts"]
    for key, value in results["control"]["artifacts"].items():
        assert (results["candidate"]["artifacts"][key] == value) == (key != "clearing")
    out = {}
    for case in data:
        mode = case["mode"]
        r = results[mode]
        pg = r["postgres"]
        assert pg["blocked"] and pg["blocks"] > 0
        assert len(case["history"]) == len(pg["summary"])
        out[mode] = replay(case, pg["summary"])
        assert out[mode] == r["model"]
        assert (
            sum(t[3] is not None for t in r["selected"].values())
            == r["expectedRefusals"]
        )
        if mode != "control":
            assert pg["stale"] == "safe" and set(r["svm"]) == {"1", "2"}
            for n, v in r["svm"].items():
                assert v["cu"] == r["selected"]["common mark G" + n][0]
                assert v["writable"] == 20 and v["refusals"] == 2
    assert out["candidate"]["balances"] == out["eager"]["balances"]
    return out


if __name__ == "__main__":
    evidence = Path(sys.argv[1]) if len(sys.argv) > 1 else here / "evidence"
    print(json.dumps(verify(evidence), sort_keys=True, indent=2))
