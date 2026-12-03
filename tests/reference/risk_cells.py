"""Compare native risk cells to explicit membership and exact rational health."""
import argparse
from fractions import Fraction
from pathlib import Path
from random import Random
import subprocess

ROOT = Path(__file__).resolve().parents[2]


def cases(seed, count, quantum):
    rng = Random(seed)
    for _ in range(count):
        direction = rng.choice((-1, 1))
        width = rng.choice((1, 4, 25)) * quantum
        lower = rng.randrange(-80, 81) * width
        upper = lower + width
        def position():
            lots = direction * rng.randint(1, 5)
            # Generate exact rational keys throughout the half-open bucket.
            numerator = rng.randrange(lower * abs(lots), upper * abs(lots))
            return (lots, direction * numerator, rng.randrange(100))
        old = {i: position() for i in range(rng.randrange(5))}
        projected = old.copy()
        generation = rng.randrange(1, 50)
        selected = rng.sample(range(7), rng.randint(1, 3))
        inputs = []
        stale = False
        for who in selected:
            prior = old.get(who)
            stamp = generation
            if prior is not None and rng.randrange(14) == 0:
                stamp -= 1
                stale = True
            if prior is not None and rng.randrange(3) == 0:
                projected.pop(who)
            else:
                projected[who] = position()
            inputs.extend([*(prior or (0, 0, 0)), stamp, *(projected.get(who) or (0, 0, 0))])
        cap = max(1, sum(abs(x[0]) for x in old.values()), rng.randrange(1, 18))
        offset = rng.randrange(64)
        mask = rng.getrandbits(64) & ~(1 << offset)
        if old:
            mask |= 1 << offset
        def totals(positions):
            return [sum(p[j] for p in positions.values()) for j in range(3)]
        price = rng.randrange(1, 200) * quantum
        index = rng.randrange(-3000, 3001) * quantum
        mm = rng.randrange(10000)
        coords = [len(old), generation, *totals(old), cap, mask, offset, price, index, mm, direction, lower, upper]
        expected = "rejected"
        if not stale and abs(totals(projected)[0]) <= cap:
            remaining = old.keys() & projected.keys()
            after_generation = generation + int(bool(projected) and not remaining)
            after_mask = (mask | (1 << offset)) if projected else (mask & ~(1 << offset))
            threshold = Fraction(price * (10000 - direction * mm), 10000) - index
            if (direction>0 and threshold<=lower) or (direction<0 and threshold>=upper):
                label = "Full"
            elif (direction>0 and threshold>=upper) or (direction<0 and threshold<lower):
                label = "Safe"
            else:
                label = "Boundary"
            for lots, weighted, _ in projected.values():
                key = Fraction(weighted, lots)
                assert lower <= key < upper
                breached = lots * (price - index - key) <= Fraction(abs(lots) * price * mm, 10000)
                assert label=="Boundary" or breached == (label=="Full")
            expected = " ".join(map(str, [len(projected), after_generation, *totals(projected), after_mask, label]))
        yield " ".join(map(str,coords+inputs)), expected


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cases",type=int,default=4096)
    parser.add_argument("--seed",type=int,default=503)
    parser.add_argument("--fine",action="store_true")
    args=parser.parse_args()
    rows=list(cases(args.seed,args.cases,10**6 if args.fine else 1))
    cmd=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(ROOT/"crates/financial-core/Cargo.toml"),"--example","risk_cells"]
    if args.fine:
        cmd.extend(["--features","fine-index"])
    run=subprocess.run(cmd,input="".join(line+"\n" for line,_ in rows),text=True,capture_output=True,check=True)
    actual=run.stdout.splitlines()
    assert len(actual)==len(rows)
    for i,((line,expected),seen) in enumerate(zip(rows,actual)):
        assert seen==expected,(args.seed,i,line,expected,seen)
    print(f"{len(rows)} independent cell updates, {actual.count('rejected')} expected refusals, seed {args.seed}, fine={args.fine}")


if __name__=="__main__":
    main()
