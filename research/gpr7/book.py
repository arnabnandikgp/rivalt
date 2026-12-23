"""Independent eager reference for the signed mixed market. All values in atoms."""

from fractions import Fraction as Q
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Leg, Market  # noqa: E402


def fee(q, price):
    return (abs(q) * price + 4999) // 5000


def expected(count, second_event=None):
    assert count % 4 == 0 and count >= 12
    n = 3 * count // 4
    price = Market(120)
    paid_fee = fee(n, 120)
    insurance = 1
    draw = min(n // 3, insurance + (count + paid_fee + 3) // 4)
    principal = 16 * n - 8 - draw
    cash = dict(A=principal + paid_fee, M=60 * n, B=60 * n, C=42, X=300, R=30 * n)
    cash.update({i: 56 if i < n else 24 for i in range(count)})
    legs = {k: Leg() for k in cash}
    vault = sum(cash.values())
    total = vault + insurance
    reserve = fees = 0
    journal = []
    owners = range(count)

    def audit():
        assert sum(a.lots for a in legs.values()) == 0
        assert sum(a.claim(price) for a in legs.values()) - reserve + sum(journal) == 0
        assert sum(cash.values()) + reserve + fees == vault and vault + insurance == total
        assert min(cash.values()) >= 0 and min(fees, reserve, insurance) >= 0

    def trade(k, q, p):
        nonlocal fees
        price.price = p
        user, maker = legs[k], legs["M"]

        def pair():
            return (
                user.lots + maker.lots,
                user.claim(price) + maker.claim(price),
                cash[k] + cash["M"] + fees,
            )

        old = pair()
        user.fill(q, p, 0)
        maker.fill(-q, p, 0)
        fees += fee(q, p)
        cash[k] -= fee(q, p)
        assert pair() == old and cash[k] >= 0

    trade("A", n, 120)
    for i in owners:
        trade(i, 1 if i < n else -1, 120)
    trade("X", 1, 120)
    trade("C", -1, 120)
    trade("C", 1, 116)
    price.price = 90
    audit()
    extra = fees // 4
    fees -= extra
    insurance += extra
    vault -= extra
    # Peer BTC fill, one atom of collateral paid as fee. BTC position
    # has no collectible loss. Opposite and its PnL stay in that market.
    cash["X"] -= 1
    fees += 1
    audit()
    price.price = 88
    old = {k: a.claim(price) for k, a in legs.items()}
    face = {k: v for k, v in old.items() if v > 0}
    debits = {k: min(-v, cash[k]) for k, v in old.items() if v < 0}
    assert [k for k in debits if debits[k] < -old[k]] == ["A"]
    debt = -old["A"] - debits["A"]
    assert all(a.lots != -n for a in legs.values())
    for k, x in debits.items():
        cash[k] -= x
    reserve = sum(debits.values()) + draw
    insurance -= draw
    vault += draw
    gross = sum(face.values())
    assert reserve - draw + debt == gross
    rights = {k: Q(v * reserve, gross) for k, v in face.items()}
    assert all(x.denominator == 1 for x in rights.values())
    assert Q(reserve, gross) == Q(3, 4)
    for k, a in legs.items():
        if a.lots:
            a.entry = Q(88)
        a.trading = rights.get(k, 0)
    legs["A"].fill(-n, 88, 0)
    legs["R"].fill(n, 88, 0)
    journal.extend((draw, -debt, sum(face[k] - rights[k] for k in face)))
    audit()
    assert all(
        20 * (cash[k] + a.claim(price)) > abs(a.lots) * 88 for k, a in legs.items() if a.lots
    )
    assert all(
        (a.lots * a.entry - cash[k] - a.trading) / a.lots == (65 if k < n else 135)
        for k, a in legs.items()
        if k in owners
    )
    m = -legs["M"].lots
    out = dict(
        count=count,
        n=n,
        m=m,
        principal=principal,
        draw=draw,
        face=int(gross),
        reserve=int(reserve),
        insurance=insurance + draw,
        fee=paid_fee,
        debt=int(debt),
        loss=int(debt - draw),
        collected=int(sum(debits.values())),
        cross=cash["X"],
        maker=int(rights["M"]),
        flat=int(rights["C"]),
        locked=int(sum(rights.get(i, 0) for i in owners)),
    )
    trade(0, 1, 88)
    trade("B", -m - 1, 88)
    audit()
    for k in ("M", "C"):
        if k == "C":
            if second_event is not None:
                second_event(cash, legs, reserve, fees, vault, insurance, draw)
            price.price = 55
            assert legs["R"].claim(price) + cash["R"] == -3 * n
        assert legs[k].lots == 0
        cash[k] += legs[k].trading
        reserve -= legs[k].trading
        legs[k].trading = 0
        audit()
    price.price = 96
    audit()
    assert reserve == out["locked"]
    return out


if __name__ == "__main__":
    for size in (12, 500, 1500, 5000, 10000):
        print(expected(size))
