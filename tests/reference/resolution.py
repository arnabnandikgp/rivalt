"""Independent default journal scenarios from actual matched fills and exhausted cash."""
from copy import deepcopy
import json
from ledger import Ledger, Rejected, SCALE


def closed_market(deficit, count=1, source=250, cap=250):
    w = Ledger({1: 100*SCALE})
    w.apply("set_initial_insurance_limit",1,cap)
    w.apply("deposit", "winner", 1000*count)
    w.apply("insurance_top_up", 1, source)
    w.apply("insurance_surplus", 1, 7)
    for i in range(count):
        who = f"short-{i}"
        w.apply("create_isolated", who, 1)
        w.apply("deposit", who, 10)
        w.apply("fill", "winner", who, 1, 1, 100*SCALE, 0)
    close = 110*SCALE + deficit
    w.apply("mark", 1, close, 0)
    for i in range(count):
        w.apply("fill", "winner", f"short-{i}", 1, -1, close, 0)
    w.apply("record_default", "short-0", 1)
    for i in range(count):
        w.apply("collect", f"short-{i}")
    return w


def protected(w, action):
    before = deepcopy(w.__dict__)
    try:
        w.apply(*action)
    except Rejected:
        assert before == w.__dict__
        return
    raise AssertionError(f"unexpectedly committed {action[0]}")


def fractional_refunds(rollover=False):
    count = 3 if rollover else 2
    w = closed_market(2*SCALE//5, count=count, cap=2)
    out = []
    for i in range(count):
        key = (1, 1, f"short-{i}")
        if i == 2:
            protected(w, ("reserve_insurance", *key, 2*SCALE//5))
            w.apply("finalized_funding_epoch", 1, 1)
        for op,args in (("reserve_insurance",(2*SCALE//5,)), ("writeoff_flat",()), ("settle_insurance",())):
            w.apply(op,*key,*args)
        m = w.markets[1]
        out.append(dict(insurance_tokens=str(m.insurance_vault), insurance_funded=str(m.insurance_funded),
                        available=str(m.pool*SCALE + m.pool_fraction), refund=str(m.insurance_refund),
                        dust=str(m.dust), journal=str(w.totals()[1][-1])))
        protected(w, ("settle_insurance", *key))
        protected(w, ("impair_only_claim", *key, "winner"))
    return out


def alternatives():
    start = closed_market(200*SCALE)
    results = {}
    for insured in (True,False):
        w = deepcopy(start)
        key = (1,1,"short-0")
        if insured:
            w.apply("reserve_insurance", *key, 225*SCALE)
        w.apply("writeoff_flat", *key)
        if insured:
            w.apply("settle_insurance", *key)
        else:
            w.apply("impair_only_claim", *key, "winner")
        protected(w, ("writeoff_flat", *key))
        protected(w, ("impair_only_claim", *key, "winner"))
        w.audit()
        m = w.markets[1]
        results["insurance" if insured else "impairment"] = dict(
            winner_cash=str(w.accounts["winner"].cash), winner_claim=str(w.accounts["winner"].legs[1].claim(m)),
            available=str(m.pool), insurance_funded=str(m.insurance_funded), journal=str(w.totals()[1][-1]))
    return results


if __name__ == "__main__":
    print(json.dumps(dict(fractional_refunds=fractional_refunds(), funding_rollover=fractional_refunds(True), alternatives=alternatives()), indent=2))
