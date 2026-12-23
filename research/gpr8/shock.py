"""Eager counterfactuals on the same real book as GPR7, in quote atoms."""

import json
import sys
from copy import deepcopy
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gpr7"))
from book import expected, Leg, Market  # noqa: E402


def shock(count):
    n = count * 3 // 4
    p = Market(55)
    state = []
    prev = expected(count, lambda *args: state.extend(deepcopy(args)))
    cash, legs, reserve, fees, vault, insurance, draw = state
    bank = vault + insurance
    old = {k: a.trading for k, a in legs.items() if a.trading > 0}
    assert sum(old.values()) == reserve == 24 * (count - n) + 3

    def audit(c, book, settled, ordinary, v, ins, total):
        assert sum(a.lots for a in book.values()) == 0
        assert sum(a.claim(p) for a in book.values()) == settled + ordinary
        assert sum(c.values()) + settled + ordinary + fees == v and v + ins == total
        assert min(min(c.values()), settled, ordinary, ins) >= 0
        assert all(book[k].trading >= x for k, x in old.items() if k != "C")

    audit(cash, legs, reserve, 0, vault, insurance, bank)
    failures = {k: int(-cash[k] - a.claim(p)) for k, a in legs.items() if cash[k] + a.claim(p) < 0}
    lots = sum(legs[k].lots for k in failures)
    gap = sum(failures.values())
    assert set(failures) == set(range(n)) | {"R"} and lots == 2 * n + 1
    assert failures["R"] == 3 * n and gap == 13 * n + 34
    assert draw == n // 3 and all(a.lots != -n for a in legs.values())
    # Upper bound only. Every eligible singleton fits one of the smaller longs.
    c, book = deepcopy((cash, legs))
    paid = saved = 0
    for k, j in zip(range(1, n), range(n, count)):
        amount = failures[k]
        assert book[j].lots == -book[k].lots == -1 and book[j].open_pnl(55) >= amount
        price = 55 + amount
        book[k].fill(-1, price, 0)
        book[j].fill(1, price, 0)
        assert -book[k].trading == c[k] == book[j].trading - old[j]
        paid += c[k]
        saved += amount
        c[k] = book[k].trading = 0
    audit(c, book, reserve, paid, vault, insurance, bank)
    assert sum(max(0, -c[k] - a.claim(p)) for k, a in book.items()) == gap - saved
    assert all(a.lots >= 0 or -a.lots > n for a in book.values())
    # Alternative starting bank. Extra insurance spent on G1 replaces equal
    # debtor principal. G2 adds an independently funded receiver and insurance.
    cash["R2"] = 10 * lots
    legs["R2"] = Leg()
    vault += cash["R2"]
    bank += cash["R2"] + gap - insurance
    insurance = gap
    audit(cash, legs, reserve, 0, vault, insurance, bank)
    pool = 0
    for k, d in failures.items():
        q = legs[k].lots
        legs[k].fill(-q, 55, 0)
        legs["R2"].fill(q, 55, 0)
        assert legs[k].trading == -cash[k] - d
        pool += cash[k] + d
        cash[k] = legs[k].trading = 0
        insurance -= d
        vault += d
    audit(cash, legs, reserve, pool, vault, insurance, bank)
    assert pool == 33 * lots and legs["R2"].lots == lots
    cash["C"] += old["C"]
    reserve -= old["C"]
    legs["C"].trading = 0
    p.price = 96
    audit(cash, legs, reserve, pool, vault, insurance, bank)
    return dict(
        rows=count,
        borrowers=len(failures),
        lots=lots,
        deficit=gap,
        exhausted_allowance=draw,
        undistributable=prev["insurance"] - draw,
        group_gap=gap - 3 * n,
        group_lots=n + 1,
        pair_upper=count - n,
        residual_lots=lots - (count - n),
        residual_gap=gap - saved,
        fresh_receiver=10 * lots,
        settlement=int(pool),
        old_locked=int(reserve),
        prior_draw_adjustment=prev["insurance"] - draw,
    )


if __name__ == "__main__":
    print(json.dumps([shock(k) for k in (500, 1500)], indent=2))
