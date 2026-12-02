"""Seeded reachable-state differential test of the pure Rust leg primitives."""
import argparse
from copy import deepcopy
from math import ceil
from pathlib import Path
import random
import subprocess

from ledger import Ledger, Leg, Rejected, SCALE, BPS

ROOT = Path(__file__).resolve().parents[2]


def fields(l):
    return [l.lots, int(l.lots*l.entry), l.lots*l.checkpoint, l.trading, l.funding]


def row(w, who, op, delta=0, price=1, minimum=0):
    a = w.accounts[who]
    m = w.markets[0]
    l = a.legs.get(0, Leg())
    values = fields(l) + [a.cash, m.pool, m.price, m.index, delta, price, minimum, m.pool_fraction, m.dust]
    return " ".join([op] + list(map(str, values)))


def expected(w, who):
    a = w.accounts[who]
    m = w.markets[0]
    l = a.legs.get(0, Leg())
    equity, surplus, admission, initial = w.health(who)
    intercept = l.lots * (l.entry-l.checkpoint) - a.cash*SCALE-l.trading-l.funding
    values = fields(l) + [a.cash,m.pool,equity,surplus*BPS,admission,ceil(initial/SCALE),intercept,m.pool_fraction,m.dust]
    assert all(int(v)==v for v in values)
    return " ".join(str(int(v)) for v in values)


def trace(seed, steps):
    rng = random.Random(seed)
    names = ("trader","maker0","maker1")
    w = Ledger({0: 2*SCALE})
    for who in names:
        w.apply("deposit",who,100_000)
    w.apply("surplus","domain",17)
    w.apply("recovery",0,100)
    commands, answers, context = [], [], []
    for step in range(steps):
        who, other = rng.sample(names,2)
        option = rng.randrange(9)
        affected = []
        if option == 8:
            third = next(name for name in names if name not in (who, other))
            sign = rng.choice((-1,1))
            first, second = rng.randrange(1,6), rng.randrange(1,6)
            p0, p1 = rng.randrange(1,8*SCALE), rng.randrange(1,8*SCALE)
            op, args = "route", (who,0,[(other,sign*first,p0),(third,sign*second,p1)],0)
            affected = [(who,row(w,who,"gross",sign*(first+second),first*p0+second*p1)),
                        (other,row(w,other,"fill",-sign*first,p0)),
                        (third,row(w,third,"fill",-sign*second,p1))]
        elif option < 4:
            lots = rng.choice((-5,-3,-1,1,2,4))
            # Include mixed prices and exact subatom remainders.
            fill = rng.randint(1,8*SCALE)
            op, args = "fill",(who,other,0,lots,fill,0)
            affected = [(who,row(w,who,"fill",lots,fill)),(other,row(w,other,"fill",-lots,fill))]
        elif option == 4:
            op, args = "mark",(0,rng.randint(1,8*SCALE),rng.randint(-2*SCALE,2*SCALE))
        elif option == 5 and 0 in w.accounts[who].legs:
            op, args = "checkpoint",(who,0)
            affected = [(who,row(w,who,op))]
        elif option == 6 and 0 in w.accounts[who].legs:
            requested = rng.randrange(1,25)
            minimum = rng.choice((0,requested))
            op, args = "pay",(who,0,requested,minimum)
            affected = [(who,row(w,who,op,requested,minimum=minimum))]
        else:
            op, args = "collect",(who,)
            affected = [(who,row(w,who,op))]
        before = deepcopy(w.__dict__)
        accepted = True
        reason = ""
        try:
            w.apply(op,*args)
        except Rejected as exc:
            assert before == w.__dict__
            assert op == "pay", (seed,step,op,exc)
            accepted = False
            reason = {"unresolved negative obligation":"reject Debt",
                      "insufficient eligible pool or claim":"reject Minimum"}[str(exc)]
        for actor, command in affected:
            commands.append(command)
            answers.append(expected(w,actor) if accepted else reason)
            context.append((seed,step,op,actor))
        # Revalue all three complete portfolios after every action, including no-ops.
        for actor in names:
            commands.append(row(w,actor,"read"))
            answers.append(expected(w,actor))
            context.append((seed,step,"read",actor))
    return commands, answers, context


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--seeds",type=int,default=24)
    parser.add_argument("--steps",type=int,default=120)
    args=parser.parse_args()
    if args.seeds<1 or args.steps<1:
        parser.error("positive run sizes required")
    cargo=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(ROOT/"v03/core/Cargo.toml"),
           "--example","oracle_compare"]
    commands, expected_rows, context = [], [], []
    for seed in range(args.seeds):
        lines, expected_result, cases = trace(seed,args.steps)
        commands.extend(lines)
        expected_rows.extend(expected_result)
        context.extend(cases)
    result=subprocess.run(cargo,input="\n".join(commands)+"\n",text=True,stdout=subprocess.PIPE,check=True)
    actual=result.stdout.splitlines()
    if len(actual)!=len(expected_rows):
        raise AssertionError((len(actual),len(expected_rows)))
    for i,(value,wanted) in enumerate(zip(actual,expected_rows)):
        if value!=wanted:
            raise AssertionError((context[i],commands[i],wanted,value))
    print(f"{args.seeds} seeds, {args.seeds*args.steps} actions, {len(actual)} Rust comparisons, "
          f"{sum(s.startswith('reject') for s in actual)} explicit refusals")


if __name__=="__main__":
    main()
