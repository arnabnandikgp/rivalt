"""Freshness and funding coverage. Cross-check deterministic time integrals against Rust."""
from collections import Counter, defaultdict
from fractions import Fraction
from itertools import product
import json
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
TICKS = 10**12
prices = 100*TICKS


def credit(rate):
    # The premium is in bps. Price is 100 quote atoms. Truncate toward zero once.
    bps = max(-100, min(100, rate/8))
    return int(prices*bps/10000)


def reference(samples, published, accepted):
    covered = weighted = 0
    for i, (t, bps) in enumerate(samples):
        stop = samples[i+1][0] if i+1 < len(samples) else 3600
        held = min(stop-t, 60)
        covered += held
        weighted += held*bps
    state = ("InsufficientCoverage" if covered < 2880 else
             "MissingBoundary" if not 3000 <= published <= accepted <= 3600 else "Covered")
    if state != "Covered":
        return state, covered, 0, 120
    return state, covered, credit(Fraction(weighted, covered)), 0


def availability():
    # Dependency screens for an otherwise eligible isolated account on A, a cross
    # account exposed to A+B, and an independent account on B. They do not clear orders.
    result = Counter()
    by_action = defaultdict(Counter)
    for a, b, due, quote, report, pending in product((False, True), repeat=6):
        result["cuts"] += 1
        mark = a and not due
        for state, ok, paused, q in (("isolated", mark, pending, quote),
                                     ("cross", mark and b, pending, quote),
                                     ("independent", b, False, True)):
            # Only A's funding is varied. The independent market has its own valid quote.
            requirements = dict(open=ok and q and not paused, reduce=ok and q,
                                owner_cancel=True, deposit_root=True, withdraw_exposed=ok,
                                pay=ok and not paused, collect=ok, liquidate=ok)
            # Each action has its own eligible fixture, e.g. reduction has a willing
            # reducing maker, liquidation has exact breach and funded receiver.
            for action, eligible in requirements.items():
                row = by_action[state+"."+action]
                # A market-wide pause also blocks independent actions on the same market.
                local = ok and q and not paused and (report or state == "independent")
                for counter in (row, result):
                    counter["opportunities"] += 1
                    counter["selective"] += int(eligible)
                    counter["market_pause"] += int(eligible and local)
                    counter["blanket"] += int(eligible and a and b and not due and quote and report and not pending)
                    # Disallowed comparison only. Count pressure to proceed using old marks.
                    stale = (action in ("collect","withdraw_exposed","liquidate","reduce","open","pay")
                             and not ok and (q or action not in ("reduce","open"))
                             and not (paused and action in ("open","pay"))
                             and (state == "independent" or not due))
                    counter["unsupported_stale_attempts"] += int(stale)
    return dict(total=result,actions=by_action)


def restart():
    # Once behind, replay only elapsed epochs. An empty closed epoch needs the
    # grace interval, irrespective of when a new price is available.
    rows = []
    for elapsed in (3600, 3719, 3720, 7200, 7320, 10800, 10920):
        for delay in (1, 10, 60):
            for cadence in ("after_each", "periodic"):
                now = elapsed
                settled = 0
                while now >= 3600*(settled+1):
                    ready = (settled+1)*3600 + 120
                    if cadence == "periodic":
                        now += (max(0,ready-now)+59)//60*60
                    else:
                        now = max(ready, now)
                    now += delay
                    settled += 1
                    if cadence == "periodic" and now >= 3600*(settled+1):
                        now += 60
                rows.append(dict(elapsed=elapsed,confirmation=delay,rule=cadence,
                                 epochs=settled,pause=now-elapsed))
    return rows


def main():
    commands, expected = [], []
    for slot, sec in product((-1,0,800,801,4000,4001),(-1,0,120,121,600,601)):
        commands.append(f"clock {slot} {sec}")
        expected.append(" ".join(str(int(0<=slot<=x and 0<=sec<=y))
                                 for x,y in ((4000,600),(800,120),(800,120))))
    clocks = len(commands)

    def submit(samples, boundary=(3600,3600)):
        commands.append("epoch "+" ".join(map(str,[*boundary,*[x for pair in samples for x in pair]])))
        value = reference(samples,*boundary)
        expected.append(" ".join(map(str,value)))
        return value

    cutoffs = []
    for duration,bound in product((2879,2880,2881,3600),
                                  ((3600,3600),(3000,3600),(2999,3600),(3600,3601),(-1,-1))):
        # Begin late, then report through the end. The first covered second is exact.
        samples = [(t,800) for t in range(3600-duration,3600,60)]
        cutoffs.append(dict(seconds=duration,boundary=bound,result=submit(samples,bound)))
    groups = defaultdict(Counter)
    examples = {}
    # One primary reporter. A standby on a separate process can relay the same
    # truthful observation during a process-only outage. No change to report authority.
    for rates,start,length,failure in product(((800,-800),(-800,800),(800,800),(-800,-800)),
                                               (0,900,1800,2700),(0,60,600,720,721,900),
                                               ("process","common")):
        ideal = credit(Fraction(sum(rates),2))
        for policy,step,offset in (("60s",60,None),("30s",30,None),("15s",15,None),
                                   ("staggered",60,30)):
            samples = []
            attempted = 0
            for t in range(0,3600,step if offset is None else offset):
                lost = start <= t < start+length
                reserve = offset is not None and t%step != 0
                attempted += 1
                if lost and not (reserve and failure == "process"):
                    continue
                samples.append((t,rates[int(t>=1800)]))
            state, covered, value, wait = submit(samples)
            for name in ("all",failure):
                g=groups[policy+"."+name]
                g.update(paths=1,scheduled=attempted,reports=len(samples),delay=wait,
                         zero_fallback=int(state!="Covered"),absolute_error=abs(ideal-value),
                         covered_error=int(state=="Covered" and value!=ideal))
                g["max_error"]=max(g["max_error"],abs(ideal-value))
            if value!=ideal:
                examples.setdefault(state,dict(policy=policy,source=failure,rates=rates,start=start,
                                               length=length,covered=covered,ticks=value,ideal=ideal))
    bias = {}
    for bps in (-2500,-800,0,800,2500):
        bias[str(bps)] = submit([(t,bps) for t in range(0,3600,60)])
    run = subprocess.run(["cargo","run","--offline","--locked","--quiet",
                          "--manifest-path",str(HERE/"Cargo.toml")],
                         text=True,input="\n".join(commands)+"\n",stdout=subprocess.PIPE,check=True)
    for i,(line,want) in enumerate(zip(run.stdout.splitlines(),expected,strict=True)):
        assert line==want, (i,line,want)
    assert groups["staggered.process"]["zero_fallback"]==0
    assert groups["staggered.common"]==groups["30s.common"]
    print(json.dumps(dict(clocks=clocks,epochs=len(commands)-clocks,cutoffs=cutoffs,bias=bias,
                          groups=groups,examples=examples,availability=availability(),restart=restart()),sort_keys=True,indent=2))


if __name__ == "__main__":
    main()
