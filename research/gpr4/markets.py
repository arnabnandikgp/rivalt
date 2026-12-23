"""Differential cutoff experiments outside the two signed subsets.

Use the independent release ledger for registration, commitments, fills, claims,
funding, collection, ordinary takeover and rollback. The comparison path uses
group sums and bounds. It never calls the release ledger's health or PnL code.
"""
from collections import Counter
from copy import deepcopy
from fractions import Fraction as Q
import json
from pathlib import Path
import random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Ledger, Leg, Journal, Rejected, SCALE as S


def venue():
    w = Ledger({0: 120*S, 1: 100*S})
    w.apply("configure_exposure_budget", 0, 8, 0)
    for i in range(2):
        owner = f"backer{i}"
        w.apply("deposit", owner, 100)
        w.apply("commit_backstop", owner, owner, f"reserve{i}", 0, 100, 2, 2, 30)
        w.apply("create_isolated", f"debt{i}", 0)
        w.apply("deposit", f"debt{i}", 34)
        for j in range(2):
            lane = f"lane{2*i+j}"
            # Same capital owner can supply two separately committed lanes.
            who = f"controller{i}"
            w.apply("deposit", who, 60)
            w.apply("commit_maker_lane", who, who, lane, 0, 50, 1, 2)
            w.apply("fill", f"debt{i}", lane, 0, 1, (118+4*j)*S, 2)
    w.apply("insurance_top_up", 0, 30)
    w.apply("set_initial_insurance_limit", 0, 5)
    w.apply("create_isolated", "other", 1)
    w.apply("deposit", "other", 100)
    w.apply("mark", 0, 90*S, 0)
    w.apply("record_default", "debt0", 0)
    return w


def snapshot_after_collection(w, debts, profits, draw):
    """Eager atomic projection, distinct from the release-only Ledger.apply.
    Retain exact rational rights separately. Do not spend or round them.
    Reassign each lot via the independent ledger's fill implementation.
    """
    m = w.markets[0]
    legs = {who: deepcopy(a.legs.get(0, Leg())) for who,a in w.accounts.items()}
    before = w.vault + m.insurance_vault
    assert 0 < draw <= min(m.insurance_funded,
                           m.insurance_limit-w.gross_draws(0,m.funding_epoch))
    insurance = m.insurance_vault-draw
    reserve = m.pool+draw
    assert m.pool_fraction == 0
    assert sum(a.cash for a in w.accounts.values()) + m.fees + reserve + insurance == before
    for i in range(2):
        source, receiver = f"debt{i}", f"reserve{i}"
        outgoing, incoming = legs[source], legs[receiver]
        cap = w.backstops[receiver]
        assert w.health(source)[0] < 0 and w.accounts[source].cash == 0
        assert not w.accounts[source].reserved and not incoming.lots
        size = outgoing.lots
        assert size > 0 and size+cap["reserved_base"] <= cap["limit"]
        assert cap["exit_time"] is None and w.accounts[receiver].reserved == 0
        need = Q(size*m.price*m.im, 10000*S)
        assert w.accounts[receiver].cash >= -(-need//1)+cap["stress"]
        incoming.fill(size, m.price, m.index)
        outgoing.fill(-size, m.price, m.index)
        assert outgoing.lots == 0 and outgoing.claim(m) == -debts[source]*S
        assert incoming.lots == size and incoming.claim(m) == 0
        outgoing.trading = outgoing.funding = 0
    rights = {}
    for owner in profits:
        leg = legs[owner]
        size = leg.lots
        leg.fill(-size, m.price, m.index)
        realized = Q(leg.trading+leg.funding, S)
        assert realized == profits[owner]
        rights[owner] = realized * reserve / sum(profits.values())
        leg.trading = leg.funding = 0
        leg.fill(size, m.price, m.index)
    assert all(leg.claim(m) == 0 for leg in legs.values())
    assert sum(rights.values()) == reserve
    assert sum(leg.lots for leg in legs.values()) == 0
    return legs, rights


def trial(original, p, funding, topup):
    w = deepcopy(original)
    w.apply("mark", 0, p*S, funding*S)
    w.apply("finalized_funding_epoch", 0, 1)
    if topup:
        w.apply("deposit", "debt1", topup)
    w.apply("withdraw", "other", 1)
    w.apply("sweep", 0)
    # One receiver cannot cover both transfers. A failed ordinary insured
    # transfer or missing receiver cannot consume any of the partial allowance.
    for receiver in ["other","reserve0"]:
        before = deepcopy(vars(w))
        try:
            w.apply("takeover", 0, "debt0", receiver)
        except Rejected:
            assert vars(w) == before
        else:
            raise AssertionError("unexpected covered transfer")
    # Independent aggregate certificate. Two longs of two lots each. Four one
    # lot shorts with zero realized claims. Positive funding goes to shorts.
    assert p < 118 and 50 >= max(0,-funding)
    short_cash = 4*max(0, -funding)
    total_gain = 4*(120-p+max(0,funding))
    debtor_cash = 64+topup
    total_loss = 4*(120-p+funding)
    deficit = total_loss-debtor_cash
    assert deficit > 5 and 2*(120-p+funding) > 32+topup+5
    aggregate = debtor_cash+short_cash+5
    assert total_gain-aggregate == deficit-5
    # The eager reference checkpoints and collects each named obligation.
    # Compare the actual claim partition, not just a net identity.
    m = w.markets[0]
    owners = [i for i,a in w.accounts.items() if 0 in a.legs]
    for owner in reversed(owners):
        w.apply("collect", owner)
    m = w.markets[0]
    full = {i: Q(w.accounts[i].legs[0].claim(m),S) for i in owners}
    debts = {i:-x for i,x in full.items() if x<0}
    profits = {i:x for i,x in full.items() if x>0}
    assert set(debts) == {"debt0","debt1"} and sum(debts.values()) == deficit
    assert len(profits)==4 and sum(profits.values()) == total_gain
    assert m.pool+5 == aggregate
    # The reference has actual independent capacity. No 2-lot profitable
    # opposite is available for a full ADL pair. Never relabel untransferred lots.
    for i in range(2):
        receiver=f"reserve{i}"
        assert w.backstops[receiver]["limit"] == 2
        assert w.accounts[receiver].cash >= (2*p+9)//10 + 2
        assert all(w.accounts[name].legs[0].lots == -1 for name in profits)
    cash = {name:a.cash for name,a in w.accounts.items()}
    before = w.vault
    allowance = m.insurance_limit-w.gross_draws(0,m.funding_epoch)
    draw = min(deficit, m.insurance_funded, allowance)
    assert draw==5
    journals = [Journal(1,0,"insurance_draw",draw)]
    journals += [Journal(2,0,"debt_writeoff",x) for x in debts.values()]
    reserve = m.pool+draw
    rights = {i:amount*Q(reserve,sum(profits.values())) for i,amount in profits.items()}
    journals += [Journal(2,0,"claim_impairment",amount-rights[i]) for i,amount in profits.items()]
    quantity = {i:w.accounts[i].legs[0].lots for i in owners}
    for i in range(2):
        quantity[f"reserve{i}"] = quantity[f"debt{i}"]
        quantity[f"debt{i}"] = 0
    # Rebase every continuing position to P*,F*. Compare its key with
    # independent position-level W and the aggregate for a later market move.
    assert sum(quantity.values()) == 0
    assert sum(cash.values())+m.fees+reserve == before+draw
    legs, projected = snapshot_after_collection(w,debts,profits,draw)
    assert projected == rights
    assert all(legs[k].lots == v for k,v in quantity.items())
    assert sum(rights.values())-reserve+sum(Q(j.adjustment(),S) for j in journals)==0
    assert cash["controller0"] == cash["controller1"] == 20
    for name, award in rights.items():
        entry = 118+4*(int(name[-1])%2)
        assert award == Q((entry-p+max(0,funding))*aggregate,total_gain)
        assert cash[name] == 50+min(0,funding)
    for delta_p, delta_f in ((0,0),(-3,2),(4,-1)):
        current = {i:q*(delta_p-delta_f)+rights.get(i,0) for i,q in quantity.items()}
        future = deepcopy(m)
        future.price += delta_p*S
        future.index += delta_f*S
        assert all(Q(legs[i].claim(future),S)+projected.get(i,0) == value
                   for i,value in current.items())
        assert sum(current.values()) == reserve
        for i,q in quantity.items():
            if not q:
                continue
            wgt = q*(p-funding)-cash[i]-rights.get(i,0)
            h = cash[i]+current[i]-Q(abs(q)*(p+delta_p),20)
            assert q*(p+delta_p-funding-delta_f)-wgt-Q(abs(q)*(p+delta_p),20)==h
    return dict(face=total_gain, reserve=reserve, deficit=deficit, due_cash=short_cash)


def churn():
    """An envelope is a certificate of sufficient conditions. Expiry means
    fall back to exact row processing. Measure misses as well as successes."""
    rng=random.Random(4217)
    stats=Counter()
    # Independent one-lot shorts with heterogeneous entries and cash.
    # No orders. Require capacity for any funding debit, an unchanged
    # physical tick and positive maintenance surplus. No account mutation.
    for _ in range(256):
        positions=[(rng.randrange(116,125,2),rng.randrange(30,51)) for _ in range(128)]
        for _ in range(8):
            p=rng.randrange(85,122)
            f=rng.randrange(-3,4)
            width=rng.choice([3,16,64,256])
            cash_need=max(-f,0)
            # Half reserve here tests location proofs independently of the
            # waterfall. Compare at exact rational precision.
            cells={}
            for i,(entry,cash) in enumerate(positions):
                cells.setdefault((entry+cash)//width,[]).append(i)
            for slot,group in cells.items():
                stats["cells"]+=1
                low=min(positions[i][0] for i in group)
                high=max(positions[i][0] for i in group)
                base=min(sum(positions[i]) for i in group)
                lower=2*base-(high-p+max(f,0))
                backed=min(positions[i][1] for i in group)>=cash_need
                certified=(low>p and backed and lower>=2*slot*width
                           and lower*10>21*p-20*f)
                exact=True
                total=0
                for i in group:
                    e,c=positions[i]
                    gain=e-p+max(f,0)
                    award=Q(gain,2)
                    fresh=c-cash_need+award+p-f
                    exact &= (e>p and c>=cash_need and fresh//width==slot
                              and c-cash_need+award>Q(p,20))
                    total+=fresh
                    stats["positions"]+=1
                if certified:
                    assert exact
                    assert total == sum(Q(e+c)-Q(e-p+max(f,0),2) for e,c in (positions[i] for i in group))
                    stats["certified"]+=len(group)
                elif exact:
                    stats["conservative_fallback"]+=len(group)
                else:
                    stats["needs_exact_work"]+=len(group)
            positions[rng.randrange(128)]=(rng.randrange(116,125,2),rng.randrange(30,51))
    assert sum(stats[k] for k in ("certified","conservative_fallback","needs_exact_work"))==stats["positions"]
    return stats


def run():
    w=venue()
    trials=[trial(w,p,f,d) for p in range(86,94) for f in range(-3,4) for d in [0,3,7]]
    return dict(books=len(trials),due_cash=sum(bool(t["due_cash"]) for t in trials),
                min_face=min(t["face"] for t in trials),max_face=max(t["face"] for t in trials),
                max_loss=max(t["deficit"] for t in trials),proofs=churn())


if __name__=="__main__":
    print(json.dumps(run(),sort_keys=True,indent=2))
