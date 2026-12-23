"""Independent eager replay in atoms. The on-chain prototype uses integer subatoms."""

from copy import deepcopy
from fractions import Fraction as Q
import json
from pathlib import Path
from random import Random
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr8"))
from offset import pair, expected, Market, U  # noqa: E402


def crash(count):
    # The predecessor callback occurs just before the payment to C.
    state = []
    initial = expected(count, lambda *args: state.extend(deepcopy(args)))
    cash, legs, reserve, fees, vault, insurance, draw = state
    n = 3 * count // 4
    s = count - n
    p = Market(55)
    assert draw == s and initial["draw"] == s
    assert legs["C"].trading == 3
    cash["C"] += 3
    reserve -= 3
    legs["C"].trading = 0
    assert reserve == 24 * s
    old = {k: a.trading for k, a in legs.items()}
    journal = []
    dust = 0

    def check():
        assert sum(a.lots for a in legs.values()) == 0
        assert sum(a.claim(p) for a in legs.values()) - reserve + sum(journal) == 0
        assert sum(cash.values()) + fees + reserve + dust == vault and min(cash.values()) >= 0

    check()
    distressed = [k for k, a in legs.items() if cash[k] + a.claim(p) < 0]
    assert set(distressed) == set(range(n)) | {"R"}
    eligible = [
        k
        for k, a in legs.items()
        if a.lots < 0 and a.open_pnl(55) >= 0 and 20 * (cash[k] + a.claim(p)) > 55 * abs(a.lots)
    ]
    # A surviving G1 award certifies the old tier on this specific book.
    eligible.sort(key=lambda k: not old[k])
    assert eligible[-1] == "B" and len(eligible) == s + 1
    need = sum(legs[k].lots for k in distressed)
    assert need == 2 * n + 1
    original = {k: abs(legs[k].lots) for k in eligible}
    lost_hedges = 0
    for k in distressed:
        legs[k].fill(-legs[k].lots, 55, 0)
    left = need
    for k in eligible:
        take = min(original[k], left)
        legs[k].fill(take, 55, 0)
        left -= take
        lost_hedges += int(take > 0)
    assert left == 0 and legs["B"].lots == -1 and legs["X"].lots == 1
    check()  # Both sides closed at the same mark. No cash movement yet.
    paid = loss = 0
    gains = {}
    for k, a in legs.items():
        value = a.claim(p) - old[k]
        assert value.denominator == 1
        if value < 0:
            cost = min(cash[k], -value)
            cash[k] -= cost
            paid += cost
            loss += -value - cost
        elif value > 0:
            gains[k] = value
        if a.lots:
            a.entry = Q(55)
        a.trading = old[k]
    assert cash["X"] == 233 and cash["R"] == 0
    gross = sum(gains.values())
    assert set(gains) == set(eligible) and paid + loss == gross
    amounts = {k: Q(int(v * U * paid / gross), U) for k, v in gains.items()}
    dust = paid - sum(amounts.values())
    assert 0 <= dust * U < len(eligible)
    for k, award in amounts.items():
        legs[k].trading += award
    # Operation-derived adjustments. The transfer to market dust is
    # outside settlement resources and outside the claimant population.
    cut = sum(gains[k] - amounts[k] for k in eligible)
    journal.extend([-loss, cut, -dust])
    reserve += paid - dust
    check()
    locked = Q(-(-amounts["B"] * U // original["B"]), U)
    payments = {}
    for k in eligible:
        unlocked = legs[k].trading - (locked if k == "B" else 0)
        payment = int(unlocked)
        before = legs[k].trading + cash[k]
        legs[k].trading -= payment
        cash[k] += payment
        reserve -= payment
        assert before == legs[k].trading + cash[k] and 0 <= unlocked - payment < 1
        payments[k] = payment
    check()
    assert legs["B"].trading >= locked
    assert all(cash[k] == 0 for k in distressed)
    mirror = pair(count, False)
    assert mirror["loss"] == loss and mirror["funded"] == paid and mirror["dust_units"] == dust * U
    return dict(
        grouped=count,
        insurer_left=int(insurance),
        drawn=draw,
        matched=need,
        affected=lost_hedges,
        first_generation=int(sum(old.values())),
        gross=int(gross),
        collected=int(paid),
        deficit=int(loss),
        dust=int(dust * U),
        single=int(amounts[n] * U),
        large=int(amounts["B"] * U),
        lock=int(locked * U),
        small_payment=payments[n],
        big_payment=payments["B"],
        total_payment=sum(payments.values()),
        small_residual=int(sum(legs[k].trading for k in range(n, count)) * U),
        remaining_claims=int(reserve * U),
        remaining_cash=int(cash["X"]),
        cut=int(cut * U),
    )


def windows(count):
    # Model review cost at 10 authenticated triples per batch. A fresh
    # sequence is required at commit only. Any watched page mutation
    # invalidates the whole review, regardless of economic direction.
    runs = []
    for label, period, stops in [
        ("oracle only", 0, 0),
        ("busy then quiet", 7, 2 * count // 10),
        ("continuous", 7, 4 * count // 10),
    ]:
        index = restarts = 0
        for step in range(1, 4 * count // 10 + 1):
            if period and step <= stops and step % period == 0:
                index = 0
                restarts += 1
            index += 10
            if index == count:
                break
        assert (index == count) == (label != "continuous")
        runs.append(
            dict(
                book=count, updates=label, batches=step, restarts=restarts, complete=index == count
            )
        )
    return runs


def mixed():
    # Whole lots, both sides, multiple ages, prior profits, a heterogeneous
    # price distribution. Compare a grouped prefix against lot-by-lot FIFO.
    rng = Random(10210)
    stats = dict(held=0, matched=0, rejected_losing=0, zero_profit_closed=0)
    for i in range(4096):
        side = (-1) ** i
        need = rng.randint(1, 36)
        mark = rng.randint(50, 150)
        # Each row uses a distinct opening serial. Positive cash alone is
        # insufficient. An old award cannot rescue a losing hedge.
        rows = []
        for serial in range(rng.randint(1, 12)):
            qty = rng.randint(1, 7)
            basis = mark + rng.randint(-9, 9)
            cash = rng.randint(0, 40)
            prior = rng.randint(0, 6)
            q = -side * qty
            gain = q * (mark - basis)
            healthy = 20 * (cash + prior + gain) > qty * mark
            rows.append((serial, q, basis, cash, prior))
            stats["rejected_losing"] += int(gain < 0 and healthy)
        rng.shuffle(rows)
        lots = []
        for age, q, basis, cash, prior in rows:
            pnl = Q(mark - basis) * q
            if pnl >= 0 and cash + prior + pnl > Q(abs(q) * mark, 20):
                lots.extend([age] * abs(q))
        selected = sorted(lots)[:need]
        rem = need
        fills = {}
        for age, q, basis, cash, prior in sorted(rows):
            profit = q * mark - q * basis
            if profit < 0 or (profit + prior + cash) * 20 <= abs(q) * mark:
                continue
            take = min(rem, abs(q))
            fills[age] = take
            rem -= take
        if rem:
            assert len(selected) < need
            stats["held"] += 1
            continue
        assert sum(fills.values()) == need
        for age, q, basis, cash, prior in rows:
            qty = fills.get(age, 0)
            assert qty == selected.count(age)
            if not qty:
                continue
            stats["zero_profit_closed"] += int(mark == basis)
            after = q + side * qty
            assert after * q >= 0 and abs(after) < abs(q)
            # The remaining and realized components reconstruct the original gain.
            assert after * (mark - basis) - side * qty * (mark - basis) == q * (mark - basis)
        stats["matched"] += 1
    assert min(stats.values()) > 0
    return stats


def run():
    sizes = [500, 1500, 5000]
    return dict(
        books=[crash(k) for k in sizes],
        progress=[r for k in sizes for r in windows(k)],
        selection=mixed(),
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
