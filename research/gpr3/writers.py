"""Host control for incremental liabilities. Does not import or emulate the SBF adapter."""
from collections import Counter
from copy import deepcopy
import json
from pathlib import Path
import random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Ledger, Leg, Rejected, SCALE as S  # noqa: E402


def contribution(leg, isolated):
    if not isolated:
        return int(leg != Leg()), 0
    if leg.lots or leg.trading < 0 or leg.funding:
        return 1, 0
    return 0, leg.trading


def scan(book, mid):
    count = face = 0
    for a in book.accounts.values():
        p = a.legs.get(mid)
        if p is None:
            continue
        # Deliberately independent of contribution() and of how the trade got here.
        if a.isolated_market == mid and not p.lots and p.funding == 0 and p.trading >= 0:
            face += p.trading
        elif any((p.lots, p.trading, p.funding, p.checkpoint, p.entry)):
            count += 1
    return count, face


def census():
    rng = random.Random(31107)
    book = Ledger({0: 100*S, 1: 100*S})
    # Each stripe holds a signed count change and signed balance change.
    stripes = [[[0, 0] for _ in range(4)] for _ in range(2)]
    cases = Counter()
    negative = 0

    def act(people, *action):
        nonlocal negative
        before = deepcopy(book)
        try:
            book.apply(*action)  # The independent ledger audits all three laws at commit.
        except Rejected:
            assert vars(book) == vars(before)
            cases[action[0] + "_refused"] += 1
            return
        cases[action[0]] += 1
        for mid in book.markets:
            s = stripes[mid][rng.randrange(4)]
            for person in people:
                for sign, state in [(-1, before), (1, book)]:
                    if person in state.accounts:
                        account = state.accounts[person]
                        d, f = contribution(account.legs.get(mid, Leg()), account.isolated_market == mid)
                        s[0] += sign*d
                        s[1] += sign*f
            assert tuple(map(sum, zip(*stripes[mid]))) == scan(book, mid)
            negative += int(any(x[0] < 0 for x in stripes[mid]))

    for i in range(12):
        if i < 8:
            act([i], "create_isolated", i, i % 2)
        act([i], "deposit", i, 200)
    for _ in range(2200):
        mid = rng.randrange(2)
        a, b = rng.sample(list(range(mid, 8, 2)) + list(range(8, 12)), 2)
        op = rng.randrange(12)
        if op < 5:
            price = book.markets[mid].price + rng.randint(-3, 3)*S
            act([a, b], "fill", a, b, mid, rng.choice([-3, -1, 1, 3]), price, 2)
        elif op == 5:
            act([], "mark", mid, rng.randint(75, 125)*S, rng.randint(-5, 5)*S)
        elif op == 6:
            act([a], "collect", a)
        elif op == 7:
            act([a], "withdraw", a, 4)
        elif op == 8:
            act([a], "deposit", a, 9)
        elif op == 9:
            act([], "sweep", mid)
        elif op == 10 and mid in book.accounts[a].legs:
            act([a], "pay", a, mid, 60, 1)
        elif mid in book.accounts[a].legs:
            act([a], "checkpoint", a, mid)
    # Negative control. If a non-fill writer extinguishes a claim and fails
    # to post the delta, do the normal invariants still pass? They do.
    w = Ledger({0: 100*S})
    for name in ["short", "long"]:
        w.apply("create_isolated", name, 0)
        w.apply("deposit", name, 100)
    w.apply("fill", "long", "short", 0, 1, 100*S, 2)
    w.apply("mark", 0, 90*S, 0)
    w.apply("fill", "short", "long", 0, 1, 90*S, 2)
    before = scan(w, 0)
    w.apply("collect", "long")
    middle = scan(w, 0)
    w.apply("pay", "short", 0, 10, 10)
    after = scan(w, 0)
    assert (before, middle, after) == ((1, 10*S), (0, 10*S), (0, 0))
    assert negative and cases['collect'] and cases['pay'] and cases['withdraw_refused']
    return dict(actions=cases, negative_stripe_observations=negative,
                omission_control=[before, middle, after])


def cross():
    # Independently funded profitable legs. Cross debtor is flat with 60 after fees.
    w = Ledger({i: 100*S for i in range(3)})
    w.apply("deposit", "shared", 64)
    w.apply("deposit", "unrelated", 100)
    for i in [1, 0]:  # Insert in reverse order.
        w.apply("create_isolated", i, i)
        w.apply("deposit", i, 300)
        w.apply("fill", "shared", i, i, 1, 100*S, 2)
    for i in [1, 0]:
        # The one-atom execution improvement funds the closing fee even below IM.
        w.apply("mark", i, 49*S, 0)
        w.apply("fill", "shared", i, i, -1, 50*S, 2)
    assert w.accounts['shared'].cash == 60
    snapshot = deepcopy(vars(w))
    try:
        w.apply_atomic([("collect", "shared"), ("withdraw", "shared", 1)])
    except Rejected:
        assert snapshot == vars(w)
    else:
        raise AssertionError("spent collateral twice")
    w.apply("collect", "shared")
    w.apply("collect", "shared")
    w.apply("withdraw", "unrelated", 100)
    result = {i: [w.markets[i].pool, w.accounts["shared"].legs[i].trading // S] for i in [0, 1]}
    assert result == {0: [50, 0], 1: [10, -40]}
    return result


if __name__ == "__main__":
    print(json.dumps(dict(cross_pool_and_claim=cross(), census=census()), indent=2, sort_keys=True))
