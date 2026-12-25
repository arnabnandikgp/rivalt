"""Use the unmodified reference Ledger for ordinary operations and a local copy
of the proposed owner action. All prices and amounts in this file are whole atoms.
"""
from copy import deepcopy
from fractions import Fraction
from math import ceil
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "tests/reference"))
from ledger import Ledger, Leg, Market, Rejected, SCALE, require  # noqa: E402


def fee(q, price):
    return (abs(q) * price * 2 + 9999) // 10000


def integer(value):
    assert int(value) == value
    return int(value)


def at(w, k, mid=1):
    return w.accounts[k].legs.get(mid, Leg())


def available(w, k, mid=1):
    """Largest same-direction addition in the current flat-price snapshot.
    Returns a pair of capacities (long, short), independently usable.
    """
    cap = w.backstops[k]
    m = w.markets[mid]
    if cap["exit_time"] is not None and w.time >= cap["exit_time"]:
        return (0, 0)
    eligible = w.health(k)[2] // SCALE - cap["stress"]
    if eligible < 0:
        return (0, 0)
    bound = min(cap["limit"] - cap["reserved_base"], eligible * 10000 * SCALE // (m.price * m.im))
    q = at(w, k, mid).lots
    return max(0, bound-q), max(0, bound+q)


def unwind(w, k, signed, price, *, maker="M", mid=1, owner=None):
    """Signed quantity sold by k. Work on a copy so a failed comparison is atomic."""
    z = deepcopy(w)
    z.sequence += 1
    m, b, a = z.markets[mid], z.accounts[k], z.accounts[maker]
    cap, mc = z.backstops[k], z.maker_lanes[maker]
    require(b.isolated_market == a.isolated_market == mid and cap["source"] != mc["source"], "lane")
    require((owner or b.owner) == b.owner and not z.market_restricted(mid), "consent")
    require(not cap["reserved_base"] and not b.reserved and z.health(k)[1] > 0, "held")
    q = at(z, k, mid).lots
    require(signed*q > 0 and abs(signed) <= abs(q) and price > 0, "strict reduction")
    cost = fee(signed, price)
    require(b.cash >= cost, "funded fee")
    b.cash -= cost
    m.fees += cost
    m.lifetime_fees += cost
    before = at(z, maker, mid).lots
    b.legs[mid].fill(-signed, price*SCALE, m.index)
    a.legs.setdefault(mid, Leg()).fill(signed, price*SCALE, m.index)
    after = at(z, maker, mid).lots
    require(abs(after)+mc["reserved_base"] <= mc["limit"], "maker base")
    require(abs(q-signed) <= cap["limit"], "receiver base")
    _, surplus, eligible, im = z.health(k)
    require(surplus > 0 and eligible >= (ceil(im/SCALE)+cap["stress"])*SCALE, "receiver funding")
    # Quoting side starts flat in the paired sweeps and only accumulates one sign.
    require(not before or before*signed > 0, "maker outside modeled path")
    _, _, eligible, im = z.health(maker)
    stress = ceil(Fraction(abs(after)*m.price*m.maker_stress_bps, 10000*SCALE))
    require(eligible >= (ceil(im/SCALE)+stress)*SCALE, "maker funding")
    z.audit()
    return z


def market(w, mid, sign, wave, caps, capital, maker_cap=10, maker_cash=1500,
           entry=1000, margin=105, insurance=1, stress=2, prefix="", alternate=False, on_relay=None):
    """Reachable setup. The opening maker intermediates both sides and finishes flat."""
    apply = w.apply
    apply("configure_exposure_budget", mid, sum(caps)+maker_cap, 0)
    w.markets[mid].maker_stress_bps = 200
    if insurance:
        apply("insurance_top_up", mid, insurance)
    apply("set_initial_insurance_limit", mid, insurance)
    for i, (lim, cash) in enumerate(zip(caps, capital, strict=True)):
        source, name = prefix+"b"+str(i), prefix+"R"+str(i)
        apply("deposit", source, cash)
        apply("commit_backstop", source, source, name, mid, cash, lim, stress, 10)
    src, maker = prefix+"lp", prefix+"M"
    apply("deposit", src, maker_cash)
    apply("commit_maker_lane", src, src, maker, mid, maker_cash, maker_cap, 0)
    for who, amount in zip(("A", "B", "C"), (wave[0]*margin, sum(wave)*(entry*11//100), wave[1]*margin)):
        order_fees = sum(fee(n,entry) for n in (wave if who == "B" else [wave[0 if who=="A" else 1]]))
        apply("create_isolated", prefix+who, mid)
        apply("deposit", prefix+who, amount+order_fees)
    for name, n in zip(("A", "C"), wave):
        direction = -sign if name=="C" and alternate else sign
        apply("fill", prefix+name, maker, mid, direction*n, entry*SCALE, 2)
        apply("fill", prefix+"B", maker, mid, -direction*n, entry*SCALE, 2)
        if on_relay:
            on_relay(w, name)
    apply("mark", mid, (entry - sign*entry*8//100)*SCALE, 0)
    return w


def book(sign=1, wave=(9,5), caps=(10,), capital=(1202,), **kw):
    return market(Ledger({1: kw.get("entry",1000)*SCALE}),1,sign,wave,caps,capital,**kw)


def refused(w, reason, fn, *args, **kw):
    before = deepcopy(w.__dict__)
    try:
        fn(*args, **kw)
    except Rejected as e:
        assert reason in str(e), (reason, e)
        assert w.__dict__ == before
        w.audit()
        return
    raise AssertionError("expected " + reason)


def native_replay(sign=1):
    results = {}
    keys = ["A","B","C","M","R0"]
    def row(w):
        m = w.markets[1]
        w.audit()
        return dict(inventory=[at(w,k).lots for k in keys], positionCash=[w.accounts[k].cash for k in keys],
                    claims=[integer(Fraction(at(w,k).claim(m),SCALE)) for k in keys],
                    pendingFees=m.fees, settlement=m.pool,
                    returned=sum(w.funded_residual_cash.values()),
                    receiverTrading=integer(Fraction(at(w,"R0").trading,SCALE)))
    def relay(state, name):
        results["first relay" if name == "A" else "second relay"] = row(state)

    w = book(sign, capital=(110000,), entry=100000, margin=10500, maker_cash=150000,
             maker_cap=9, on_relay=relay)
    results["gap"] = row(w)
    w.apply("takeover",1,"A","R0")
    results["first takeover"] = row(w)
    refused(w,"receiver capacity",w.apply,"takeover",1,"C","R0")
    results["second held"] = row(w)
    quote = 100000 - sign*8001
    refused(w,"backstop funds",w.apply,"fill","R0","M",1,-4*sign,quote*SCALE,2)
    results["intact after refusals"] = row(w)
    results["rollback"] = row(w)
    w = unwind(w,"R0",4*sign,quote)
    results["reduced"] = row(w)
    w.apply("takeover",1,"C","R0")
    results["restored"] = row(w)
    return results
