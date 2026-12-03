"""Seeded reachable-state differential test of the pure Rust leg primitives."""
import argparse
from copy import deepcopy
from fractions import Fraction
from functools import partial
from math import ceil
from pathlib import Path
import random
import subprocess

from ledger import Ledger, Leg, Rejected, SCALE, BPS

ROOT = Path(__file__).resolve().parents[2]


def fields(l):
    return [l.lots, int(l.lots*l.entry), l.lots*l.checkpoint, l.trading, l.funding]


def row(w, who, op, delta=0, price=1, minimum=0, *, quantum=1):
    a = w.accounts[who]
    m = w.markets[0]
    l = a.legs.get(0, Leg())
    values = fields(l) + [a.cash, m.pool, m.price, m.index, delta, price, minimum, m.pool_fraction, m.dust]
    # q, cash, pool, transfer quantities and minimums remain in lots or whole atoms.
    for i in (1,2,3,4,7,8,10,12,13):
        values[i] *= quantum
    assert all(int(v)==v for v in values)
    return " ".join([op] + [str(int(v)) for v in values])


def expected(w, who, *, quantum=1):
    a = w.accounts[who]
    m = w.markets[0]
    l = a.legs.get(0, Leg())
    equity, surplus, admission, initial = w.health(who)
    intercept = l.lots * (l.entry-l.checkpoint) - a.cash*SCALE-l.trading-l.funding
    values = fields(l) + [a.cash,m.pool,equity,surplus*BPS,admission,ceil(initial/SCALE),intercept,m.pool_fraction,m.dust]
    for i in (1,2,3,4,7,8,9,11,12,13):
        values[i] *= quantum
    assert all(int(v)==v for v in values)
    return " ".join(str(int(v)) for v in values)


def trace(seed, steps, quantum=1):
    encode = partial(row, quantum=quantum)
    answer = partial(expected, quantum=quantum)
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
        option = rng.randrange(10)
        affected = []
        if option == 9:
            amount = rng.randrange(1, 26)
            op, args = "withdraw", (who, amount)
            affected = [(who, encode(w, who, op, amount))]
        elif option == 8:
            third = next(name for name in names if name not in (who, other))
            sign = rng.choice((-1,1))
            first, second = rng.randrange(1,6), rng.randrange(1,6)
            p0, p1 = rng.randrange(1,8*SCALE), rng.randrange(1,8*SCALE)
            op, args = "route", (who,0,[(other,sign*first,p0),(third,sign*second,p1)],0)
            affected = [(who,encode(w,who,"gross",sign*(first+second),first*p0+second*p1)),
                        (other,encode(w,other,"fill",-sign*first,p0)),
                        (third,encode(w,third,"fill",-sign*second,p1))]
        elif option < 4:
            lots = rng.choice((-5,-3,-1,1,2,4))
            # Include mixed prices and exact subatom remainders.
            fill = rng.randint(1,8*SCALE)
            op, args = "fill",(who,other,0,lots,fill,0)
            affected = [(who,encode(w,who,"fill",lots,fill)),(other,encode(w,other,"fill",-lots,fill))]
        elif option == 4:
            op, args = "mark",(0,rng.randint(1,8*SCALE),Fraction(rng.randint(-2*SCALE*quantum,2*SCALE*quantum),quantum))
        elif option == 5 and 0 in w.accounts[who].legs:
            op, args = "checkpoint",(who,0)
            affected = [(who,encode(w,who,op))]
        elif option == 6 and 0 in w.accounts[who].legs:
            requested = rng.randrange(1,25)
            minimum = rng.choice((0,requested))
            op, args = "pay",(who,0,requested,minimum)
            affected = [(who,encode(w,who,op,requested,minimum=minimum))]
        else:
            op, args = "collect",(who,)
            affected = [(who,encode(w,who,op))]
        before = deepcopy(w.__dict__)
        accepted = True
        reason = ""
        try:
            w.apply(op,*args)
        except Rejected as exc:
            assert before == w.__dict__
            assert op in ("pay", "withdraw"), (seed,step,op,exc)
            accepted = False
            reason = {"unresolved negative obligation":"reject Debt", "unresolved obligation":"reject Debt",
                      "insufficient eligible pool or claim":"reject Minimum", "withdrawal capacity":"reject Minimum"}[str(exc)]
        for actor, command in affected:
            commands.append(command)
            answers.append(answer(w,actor) if accepted else reason)
            context.append((seed,step,op,actor))
        # Revalue all three complete portfolios after every action, including no-ops.
        for actor in names:
            commands.append(encode(w,actor,"read"))
            answers.append(answer(w,actor))
            context.append((seed,step,"read",actor))
    return commands, answers, context


def maker_stress_cases(seed, quantum=1):
    rng = random.Random(433 + seed)
    cases = []
    for _ in range(8):
        lots = rng.choice((-4,-3,-1,1,2,5))
        execution = rng.randint(50,150)
        mark = (execution + rng.randint(-3,3))*SCALE + rng.randint(0,SCALE-1)
        stress = rng.choice((0,1,100,200,201,2500,10000))
        notional = Fraction(abs(lots)*mark, SCALE)
        im = ceil(notional/10)
        maker_loss = max(Fraction(0), Fraction(lots*(mark-execution*SCALE),SCALE))
        required = im + ceil(notional*stress/BPS) + ceil(maker_loss)
        for maker_cash in (max(1,required-1),required,required+1):
            w = Ledger({0:mark})
            w.markets[0].maker_stress_bps = stress
            w.apply("deposit","taker",1000)
            w.apply("deposit","maker",maker_cash)
            initial = deepcopy(w.__dict__)
            cmd = f"route-admit {mark*quantum} {execution} {lots} 1000 {maker_cash} {stress}"
            try:
                w.apply("fill","taker","maker",0,lots,execution*SCALE,2)
                assert maker_cash >= required
                a, b = w.accounts["taker"], w.accounts["maker"]
                _, h, e, _ = w.health("maker")
                wanted = " ".join(map(str, (w.markets[0].fees, a.legs[0].lots, b.legs[0].lots,
                                             a.cash,b.cash,int(e*quantum),int(h*BPS*quantum))))
            except Rejected as exc:
                assert str(exc) == "post-fill admission" and initial == w.__dict__ and maker_cash < required
                wanted = "reject Minimum"
            cases.append((cmd,wanted,(seed,lots,stress,maker_cash)))
    return cases


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--seeds",type=int,default=24)
    parser.add_argument("--steps",type=int,default=120)
    parser.add_argument("--fine",action="store_true",help="exercise fractional funding ticks and the fine financial profile")
    args=parser.parse_args()
    quantum=10**6 if args.fine else 1
    if args.seeds<1 or args.steps<1:
        parser.error("positive run sizes required")
    cargo=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(ROOT/"crates/financial-core/Cargo.toml"),
           "--example","oracle_compare"]
    if args.fine:
        cargo.extend(["--features","fine-index"])
    commands, expected_rows, context = [], [], []
    for seed in range(args.seeds):
        lines, expected_result, cases = trace(seed,args.steps,quantum)
        commands.extend(lines)
        expected_rows.extend(expected_result)
        context.extend(cases)
        for cmd, wanted, case in maker_stress_cases(seed,quantum):
            commands.append(cmd)
            expected_rows.append(wanted)
            context.append(case)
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
