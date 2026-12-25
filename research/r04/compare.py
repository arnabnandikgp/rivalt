"""Finite paired books, not estimated probabilities. See METHODS.md."""
from collections import Counter
from copy import deepcopy
from itertools import product
import json
from multiprocessing import Pool
from reference import SCALE, Rejected, at, available, book, fee, unwind


def transfer(w, victim, lane):
    z = deepcopy(w)
    try:
        z.apply("takeover", 1, victim, lane)
        return z
    except Rejected as e:
        if str(e) not in ("receiver capacity", "receiver funded margin", "notice effective",
                          "insufficient funded insurance"):
            raise
        return None


def choices(w, victim, sign):
    result = []
    for lane in w.backstops:
        trial = transfer(w, victim, lane)
        if trial:
            left = available(trial, lane)[int(sign < 0)]
            result.append((left, lane, trial))
    return result


def take(w, victim, sign, first=False):
    rows = choices(w, victim, sign)
    if not rows:
        return w, None
    _, key, z = rows[0] if first else min(rows)
    return z, key


def score(w, price, transferred, assigned, exit_size=0):
    m = w.markets[1]
    w.audit()
    out = abs(at(w,"M").lots)
    assert out == exit_size
    charge = fee(out, price)
    marked_cost = out * abs(m.price // SCALE - price) + charge
    r_loss = sum(at(w,k).claim(m) for k in w.backstops)
    assert r_loss + (marked_cost-charge)*SCALE == 0
    return dict(lots=transferred, full=int(all(assigned)), sold=out, fees=charge,
                cost=marked_cost, exits=int(out > 0), assignments=assigned)


def scenario(w, sign, wave, depth, spread):
    price = w.markets[1].price // SCALE - sign * spread
    first, second = wave
    rows = {}
    # Physical ceiling for any assignment without recycling, given these two arrivals.
    initial = choices(w, "A", sign)
    ceiling = any(choices(trial, "C", sign) for _, _, trial in initial)

    for label in ("first", "fit", "early", "demand", "neutral"):
        z, a = take(w,"A",sign,label=="first")
        sale = 0
        if label == "early" and a:
            for n in range(min(depth,first),0,-1):
                try:
                    z = unwind(z,a,sign*n,price)
                except Rejected:
                    continue
                sale = n
                break
        next_state, b = take(z,"C",sign,label=="first")
        if label in ("demand", "neutral") and a and not b:
            # Keepers can first seek a directly feasible assignment. Then ask the owner
            # for the smallest single exit that actually makes C fundable on this cut.
            # Post-hoc stricter mandate. The paired instructions may not increase
            # the absolute inventory carried before C arrived.
            lower = second if label == "neutral" else 1
            for n in range(lower, min(depth, first)+1):
                try:
                    x = unwind(z,a,sign*n,price)
                except Rejected:
                    continue
                attempt = transfer(x,"C",a)
                if attempt:
                    next_state, b, sale = attempt, a, n
                    break
        rows[label] = score(next_state, price, (first if a else 0)+(second if b else 0), [a,b], sale)
    return rows, ceiling


def aggregate(group, rows, ceiling):
    group["books"] += 1
    group["full_possible_by_assignment"] += int(ceiling)
    for label, record in rows.items():
        for field in ("lots","full","sold","fees","cost","exits"):
            group[label+"_"+field] += record[field]
    base = rows["fit"]
    for label in ("first","early","demand","neutral"):
        diff = rows[label]["lots"]-base["lots"]
        group[label+"_wins"] += int(diff > 0)
        group[label+"_losses"] += int(diff < 0)
    group["demand_full_beyond_assignment"] += int(rows["demand"]["full"] and not ceiling)
    group["early_paid_without_more_lots"] += int(rows["early"]["cost"]>0 and rows["early"]["lots"]<=base["lots"])
    group["fit_missed_possible"] += int(ceiling and not base["full"])
    group["demand_missed_possible"] += int(ceiling and not rows["demand"]["full"])


def run_case(case):
    sign, first, second, caps, per_lot = case
    capital = tuple(c*per_lot+2 for c in caps)
    w = book(sign,(first,second),caps,capital)
    summary = {}
    examples = {}
    for depth, spread in product((0,3,10),(1,30)):
        rows, ceiling = scenario(w,sign,(first,second),depth,spread)
        assert rows["demand"]["lots"] >= rows["fit"]["lots"]
        assert rows["fit"]["lots"] <= rows["neutral"]["lots"] <= rows["demand"]["lots"]
        if rows["neutral"]["exits"]:
            assert rows["neutral"]["sold"] >= second
        if depth == 0:
            assert rows["demand"] == rows["early"] == rows["fit"]
        if rows["demand"]["exits"]:
            assert rows["demand"]["full"] and not rows["fit"]["full"]
        for group in ("all","long" if sign>0 else "short","depth_"+str(depth),"spread_"+str(spread),
                      "capital_"+str(per_lot),"lanes_"+"_".join(map(str,caps))):
            aggregate(summary.setdefault(group, Counter()),rows,ceiling)
        flags = {"early_paid": rows["early"]["cost"] and rows["early"]["lots"] == rows["fit"]["lots"],
                 "early_hurt": rows["early"]["lots"] < rows["fit"]["lots"],
                 "demand_helped": rows["demand"]["full"] and not ceiling,
                 "first_helped": rows["first"]["lots"] > rows["fit"]["lots"],
                 "fit_helped": rows["first"]["lots"] < rows["fit"]["lots"],
                 "foreknowledge": ceiling and not rows["fit"]["full"]}
        for name, present in flags.items():
            if present and name not in examples:
                examples[name] = dict(sign=sign,wave=[first,second],caps=caps,cash=capital,depth=depth,
                                      spread=spread,policy=rows,assignment_possible=ceiling)
    return summary, examples


def main():
    domain = product((1,-1),range(1,11),range(1,11),((10,),(6,4),(4,6),(7,3)),(96,110,120))
    groups, exhibits = {}, {}
    with Pool(3) as pool:
        for part, cases in pool.imap(run_case, domain, chunksize=8):
            for key, data in part.items():
                groups.setdefault(key, Counter()).update(data)
            for name, data in cases.items():
                exhibits.setdefault(name,data)
    assert groups["all"]["books"] == 14400
    assert all(groups[k]["demand_full_beyond_assignment"]>0 for k in ("long","short"))
    print(json.dumps(dict(groups=groups,examples=exhibits),indent=2,sort_keys=True))


if __name__=="__main__":
    main()
