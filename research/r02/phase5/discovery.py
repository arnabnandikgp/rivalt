"""Compare bounded SDK discovery at landing with independent full-market and signed-domain optima."""

from pathlib import Path
from time import perf_counter
import gzip
import json
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "phase4"))
from workload import Engine, make, admission, final
from policies import exact, exhaustive, legal, net, best


def one(engine, worker, seed):
    q = (8, 12, 16, 24, 32)[seed % 5]
    rows = (1, 4, 8, 16)[seed % 4]
    buy = bool(seed % 2)
    pop = ("mixed", "sparse", "batch", "ladder", "spline", "mixed")[seed % 6]
    spec = (-2 if buy else 2, 20000, 120, 33, -21, rows, 50, 0)
    pre = make(engine, 7000 + seed, 64, q, rows, buy, False, pop)
    landing = make(engine, 7000 + seed, 64, q, rows, buy, True, pop)
    admitted, cert = admission(engine, spec, buy, q, pre + landing)
    fee = 12
    limit = q * (1040 if buy else 960)
    for n in (4, 8, 16, 32, 64):
        preview = pre[:n]
        req = dict(
            makers=[
                dict(
                    id=b.id,
                    depth=max(b.raw, default=0),
                    domain=list(b.domain),
                    points=b.raw,
                    spec=b.spec,
                    advertised=sorted(b.raw) if b.kind == "sparse" else [],
                )
                for b in preview
            ],
            q=q,
            buy=buy,
            fee=fee,
            limit=limit,
            traderSpec=spec,
        )
        worker.stdin.write(json.dumps(req) + "\n")
        worker.stdin.flush()
        selections = json.loads(worker.stdout.readline())
        for drift, live in [(False, preview), (True, landing[:n])]:
            start = perf_counter()
            optimum = exact(live, q, 2, buy, admitted, cert, fee, limit)
            oracle_ms = (perf_counter() - start) * 1000
            if n <= 8:
                assert optimum == exhaustive(live, q, 2, buy, admitted, fee, limit)

            def amount(result):
                return net(buy, result[0]) if result else None

            for s in selections:
                nominees = [live[i - 1] for i in s["ids"]]
                signed = exhaustive(nominees, q, 2, buy, admitted, fee, limit)
                feasible = []
                for v in s["menu"]:
                    assert len(v) == 3 and sum(v) == q and sum(z > 0 for z in v) <= 2
                    if any(z and z not in b.accepted for z, b in zip(v, nominees)):
                        continue
                    g = sum(b.raw[z] for z, b in zip(v, nominees) if z)
                    if legal(buy, g, admitted, fee, limit):
                        feasible.append(
                            (g, tuple((b.id, z) for z, b in zip(v, nominees) if z))
                        )
                landed = best(feasible, buy)
                if landed:
                    final(engine, spec, buy, q, live, landed[1], fee, limit)
                yield dict(
                    seed=seed,
                    n=n,
                    q=q,
                    buy=buy,
                    pop=pop,
                    portfolio=rows,
                    drift=drift,
                    **s,
                    full=amount(optimum),
                    signed=amount(signed),
                    landed=amount(landed),
                    reference_ms=oracle_ms,
                    finance_snapshot_makers=n
                    if s["mode"] in ["financial", "alternatives"]
                    else 0,
                )


def main():
    out = HERE / "results"
    out.mkdir(exist_ok=True)
    engine = Engine()
    worker = subprocess.Popen(
        ["node", "--import", "tsx", str(HERE / "discovery.ts")],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
    )
    try:
        with gzip.open(out / "discovery.jsonl.gz", "wt") as f:
            for seed in range(48):
                for row in one(engine, worker, seed):
                    f.write(json.dumps(row, separators=(",", ":")) + "\n")
    finally:
        worker.stdin.close()
        assert worker.wait() == 0
        engine.close()


if __name__ == "__main__":
    main()
