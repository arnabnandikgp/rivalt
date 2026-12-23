"""Movement, stalls and overlapping reserves. Independent host-only economic comparisons.

The signed experiment uses whole awards only. Here dollars are never rounded by
fiat: this oracle works in exact rational atoms to compare alternative timelines.
"""
from collections import Counter
from copy import deepcopy
from fractions import Fraction as Q
import json
import random
from writers import Ledger, S
from ledger import Journal, Rejected


def start():
    w = Ledger({0: 120*S, 1: 120*S})
    # Neither two-lot debtor has an eligible full-pair opposite. Each short is one lot.
    for j in range(2):
        d = f"debtor{j}"
        w.apply("create_isolated", d, 0)
        w.apply("deposit", d, 32)
        for k in range(2):
            name = f"short{2*j+k}"
            w.apply("create_isolated", name, 0)
            w.apply("deposit", name, 100)
            w.apply("fill", d, name, 0, 1, 120*S, 2)
        w.apply("deposit", f"backer{j}", 100)
    # A separate matched pair can safely reduce while a default remains unresolved.
    for who in ["buyer", "seller"]:
        w.apply("create_isolated", who, 0)
        w.apply("deposit", who, 100)
    w.apply("fill", "buyer", "seller", 0, 1, 120*S, 2)
    w.apply("create_isolated", "other", 1)
    w.apply("deposit", "other", 100)
    w.apply("mark", 0, 90*S, 0)
    w.apply("record_default", "debtor0", 0)
    w.apply("insurance_top_up", 0, 30)
    w.apply("set_initial_insurance_limit", 0, 5)
    return w


def projection(w, who):
    # Price-independent coefficients. No frozen cash, price, equity or health.
    a = w.accounts[who]
    l = a.legs[0]
    return (l.lots, l.lots*l.entry, l.trading, l.funding + l.lots*l.checkpoint,
            a.cash, a.reserved)


def collect(w, rows):
    """Project from the newest common P,F and the last source revision."""
    m = w.markets[0]
    return {i: (min(cash-reserved, max(0, -(v + min(0, u)))), u + v)
            for i, (q, basis, credit, checkpoint, cash, reserved) in rows.items()
            for u, v in [(Q(q*m.price-basis, S), Q(credit+checkpoint-q*m.index, S))]}


def solve(w, rows):
    m = w.markets[0]
    assert m.swept_fees == m.lifetime_fees // 4 and m.insurance_limit == 5
    # The eager control actually recognizes losses and collects due funding.
    full = deepcopy(w)
    owners = [key for key, a in w.accounts.items() if 0 in a.legs]
    assert set(rows) == set(owners)
    predicted = collect(w, rows)
    gains = {}
    debts = {}
    for i in owners:
        full.apply("collect", i)
        after = full.accounts[i]
        t = Q(after.legs[0].claim(m), S)
        paid = w.accounts[i].cash - after.cash
        payment, signed = predicted[i]
        assert payment == paid and t == payment + signed
        if t > 0:
            gains[i] = t
        elif t < 0:
            debts[i] = -t
    assert set(debts) == {"debtor0", "debtor1"}
    for who in debts:
        assert full.health(who)[0] < 0 and full.accounts[who].cash == 0
    assert all(a.legs[0].lots != -2 for a in full.accounts.values() if 0 in a.legs)
    debt = sum(debts.values())
    gross = sum(gains.values())
    held = full.markets[0].pool
    draw = min(debt, m.insurance_funded, m.insurance_limit)
    assert 0 < draw < debt
    # Check an independent, named journal through an atomic takeover and seal.
    reserve = held + draw
    changes = [Journal(1, 0, "insurance_draw", draw)]
    external_source = m.insurance_vault - draw
    physical = full.vault + draw

    def audit(net, claims, pool):
        assert net == 0
        assert pool + m.fees + sum(cash.values()) == physical
        assert claims - pool + sum(Q(j.adjustment(), S) for j in changes) == 0
        assert min(cash.values()) >= 0
        assert sum(a for _, _, _, a in w.transfers) + m.insurance_vault == physical + external_source
        assert 0 <= draw <= m.insurance_funded

    q = {i: a.legs[0].lots for i, a in full.accounts.items() if 0 in a.legs}
    cash = {i: a.cash for i, a in full.accounts.items()}
    for j in range(2):
        assert cash[f"backer{j}"]*S >= Q(12*m.price*2, 100)
        q[f"backer{j}"] = q[f"debtor{j}"]
        q[f"debtor{j}"] = 0
    audit(sum(q.values()), gross-debt, reserve)
    indirect = reserve + debt - sum(Q(x.adjustment(), S) for x in changes)
    assert indirect == gross
    eager = {i: Q(reserve * g, gross) for i, g in gains.items()}
    changes.extend(Journal(2, 0, "debt_writeoff", value) for value in debts.values())
    changes.extend(Journal(2, 0, "claim_impairment", g-eager[i]) for i, g in gains.items())
    audit(sum(q.values()), sum(eager.values()), reserve)
    # Reconstruct in the opposite order. Withdraw nothing on an open position.
    lazy = {i: (paid+signed) * Q(reserve, indirect)
            for i, (paid, signed) in reversed(list(predicted.items())) if signed+paid > 0}
    assert eager == lazy
    return dict(reserve=reserve, gross=gross, shortfall=debt-draw, winners=len(lazy))


def movements():
    rng = random.Random(20261223)
    base = start()
    names = [i for i, a in base.accounts.items() if 0 in a.legs]
    stats = Counter()
    for _ in range(128):
        w = deepcopy(base)
        rows = {i: projection(w, i) for i in names}
        stale = deepcopy(rows)
        rng.shuffle(names)
        # Simulate loss of the keeper. The replacement keeps only ledger versions.
        dirty = set()
        before_sweep = [
            ([], ("mark", 0, rng.randint(87, 94)*S, rng.randint(-2, 2)*S)),
            ([], ("finalized_funding_epoch", 0, 1)),
            (["debtor0"], ("deposit", "debtor0", rng.randint(1, 5))),
            (["short0"], ("withdraw", "short0", 7)),
            (["short1"], ("checkpoint", "short1", 0)),
            (["buyer", "seller"], ("fill", "buyer", "seller", 0, -1, 90*S, 2)),
            ([], ("withdraw", "other", 2)),
        ]
        # Vary whether funding lands before the reduction.
        if rng.getrandbits(1):
            before_sweep.insert(0, before_sweep.pop(5))
        for people, action in before_sweep:
            w.apply(*action)
            stats["admitted_actions"] += 1
            if people:
                stats["scoped_freeze_would_delay_actions"] += 1
                dirty.update(people)
            if action[0] == 'mark':
                stats["cached_health_values_invalidated"] += sum(bool(v[0]) for v in rows.values())
            # Pessimistic comparator, one completed pass discarded on every revision.
            stats["all_restarts_rows"] += len(names) if people or action[0] in ('mark', 'finalized_funding_epoch') else 0
        w.apply("sweep", 0)
        assert collect(w, stale) != collect(w, {i: projection(w, i) for i in names})
        stats["stale_snapshot_mismatches"] += 1
        # Reject a cached list with outstanding changes. Re-read only dirty rows.
        assert dirty
        for i in names:
            if i in dirty:
                rows[i] = projection(w, i)
                dirty.remove(i)
                stats["revisited_rows"] += 1
        assert not dirty
        result = solve(w, rows)
        assert result['gross'] == result['reserve'] + result['shortfall']
        stats["full_book_agreements"] += 1
    # Cure must still work, even if the original keeper never came back.
    w = deepcopy(base)
    w.apply("deposit", "debtor0", 30)
    assert w.health("debtor0")[0] == 0 and w.health("debtor1")[0] < 0
    assert w.market_restricted(0)
    # A moving market creates *new* breaches independently of the old observation.
    w.apply("mark", 0, 250*S, -2*S)
    assert w.health("short0")[0] < 0 and w.health("debtor1")[0] > 0
    assert w.market_restricted(0)
    # Roll back a valid late mutation when the second action cannot execute.
    snapshot = deepcopy(vars(w))
    try:
        w.apply_atomic([("deposit", "short0", 2), ("withdraw", "short0", 150)])
    except Rejected:
        assert snapshot == vars(w)
    else:
        raise AssertionError("unexpected overdraft")
    return stats


def overlap():
    """A separate accounting control with two realized losses and two generations.
    Each distinct vintage of winners owns its own paid-for, previously impaired award.
    The second draw can use only the residual epoch allowance.
    """
    old = {("trader", 0): 12, ("vault", 0): 6}
    reserve = {0: 18}
    # Initial state is a balanced prior slice. The held amount is a liability too.
    cash = {("trader", 0): 90, ("vault", 0): 100}
    face = {}
    paid = set()
    rights = dict(old)
    postings = []
    bank = sum(cash.values()) + 18
    insurance = 2
    inflows = bank + insurance
    drawn = 0
    checks = 0
    live = {}

    def audit():
        nonlocal checks
        net = sum(row[0] for row in live.values())
        marked = sum(q*90-cost for q, cost in live.values())
        assert net == 0
        assert sum(cash.values()) + sum(reserve.values()) == bank
        assert bank + insurance == inflows
        assert all(value >= 0 for value in cash.values())
        assert marked + sum(rights.values()) - sum(reserve.values()) + sum(postings) == 0
        assert 0 <= drawn <= 5
        for gen, amount in reserve.items():
            assert amount >= 0 and sum(v for (_, g), v in rights.items() if g == gen) == amount
        checks += 1

    def pay(key):
        # Claimant-triggered. Delayed by the active hold in the signed experiment.
        assert key in rights and key not in paid
        owner, gen = key
        amount = rights.pop(key)
        reserve[gen] -= amount
        cash[(owner, 0)] += amount
        paid.add(key)
        audit()

    audit()
    for g, contribution in [(1, 9), (2, 15)]:
        if g == 2:
            insurance += 8  # actual top-up while the same gross epoch cap is active
            inflows += 8
            audit()
        debtor = ("debtor", g)
        receiver = ("backer", g)
        cash[debtor] = contribution
        cash[receiver] = 50
        bank += contribution + 50
        inflows += contribution + 50
        # Net after collection of historical losses: two independent flat winners
        # and a matched opposite opened at the current mark, with no ADL profit.
        # Two lots at 105, mark 90. Signed gains 10 + 20.
        live[debtor] = (2, 210)
        live[("opposite", g)] = (-2, -180)
        face[("trader", g)], face[("vault", g)] = 10, 20
        loss = 30 - contribution
        draw = min(5 - drawn, insurance, loss)
        drawn += draw
        insurance -= draw
        bank += draw
        postings.append(draw)
        outside = sum(rights.values())
        available = cash[debtor] + draw
        cash[debtor] = 0
        reserve[g] = available
        pool = sum(reserve.values())
        indirect = pool + loss - sum(postings) - outside
        assert indirect == 30
        # Atomic exposure transfer and cancellation. Neither previous award is charged again.
        live[receiver] = (2, 180)
        del live[debtor]
        postings.append(-loss)
        for who in ("trader", "vault"):
            key = (who, g)
            award = Q(face[key]*available, indirect)
            rights[key] = award
            postings.append(face[key]-award)
        audit()
        assert all(rights[k] == v for k, v in old.items())
    assert drawn == 5 and insurance == 5
    peak = dict(reserve)
    # Partial-atom awards remain exact in the accounting oracle. Only whole atoms
    # are transferred to a funded cash account in this fixture.
    for key in [("vault", 2), ("trader", 0), ("trader", 2), ("vault", 0)]:
        assert rights[key].denominator == 1
        pay(key)
    assert reserve == {0: 0, 1: 11, 2: 0}
    assert rights == {("trader", 1): Q(11, 3), ("vault", 1): Q(22, 3)}
    assert not set(rights) & paid
    return dict(peak=peak, held=11, draws=drawn, discharges=len(paid), audits=checks)


def progress():
    """Operation-count comparisons, not runtime measurements. No fair scheduling assumed."""
    rng = random.Random(902)
    result = {}
    for writes in (0, 1, 8, 16):
        count = 1500
        dirty = set(range(count))
        inspected = 0
        for round_number in range(1, 301):
            # Deterministic page-sized progress, and writers touching already checked rows.
            remove = sorted(dirty)[:16]
            dirty.difference_update(remove)
            inspected += len(remove)
            if not dirty:
                break  # final checks and seal commit together
            clean = sorted(set(range(count)) - dirty)
            dirty.update(rng.sample(clean, min(writes, len(clean))))
        result[writes] = dict(rounds=round_number, reads=inspected, pending=len(dirty))
    assert result[0]["rounds"] == 94 and result[16]["pending"] == 1500
    return result


if __name__ == "__main__":
    print(json.dumps(dict(movement=movements(), generations=overlap(),
                          dirty_work=progress()), indent=2, sort_keys=True))
