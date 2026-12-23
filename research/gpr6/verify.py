"""Independent position replay and checks against compact native observations."""
from fractions import Fraction as Q
import json
from pathlib import Path

import workloads
import partitions
from books import Leg, Market, fee

HERE = Path(__file__).resolve().parent
HASH = {
    "release": "aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae",
    "previous": "83f4991ce1e678231012871ef1492f8d08703021050b50b1a70696ab57cc24cd",
    "lazy": "a91b5d4e84fc873e3d9cbe2c484e9679003e0987b742d6aa99fbdb18b9dbae9a",
}


def load(name):
    return json.loads((HERE/"evidence"/(name+".json")).read_text())


def financial(obs, count):
    """Exact per-owner replay. No aggregate debit or risk planner in the oracle."""
    name = obs["mode"]
    n = 3*count//2
    commission = fee(n,120)
    cap = n//3
    insurance = 1
    principal = 16*n-min(cap, insurance+(count+commission)//4)
    assert [int(obs[k]) for k in ("n","fee","principal")] == [n,commission,principal]
    cash = dict(A=principal+commission, M=60*n, B=60*n, C=20*n+commission, R=30*n)
    cash.update({i:41*(1+i%2)+1 for i in range(count)})
    legs = {k:Leg() for k in cash}
    fees = pool = 0
    vault = sum(cash.values())
    physical = vault+insurance
    journal = []
    market = Market(120)
    owners = range(count)
    shards = list(map(int,obs["shards"]))
    assert len(shards)==count and set(shards)=={0,1}

    def audit():
        assert sum(leg.lots for leg in legs.values())==0
        assert sum(cash.values())+fees+pool==vault and insurance+vault==physical
        assert min(cash.values())>=0 and min(insurance,fees,pool)>=0
        assert sum(leg.claim(market) for leg in legs.values())-pool+sum(journal)==0

    def trade(k, q, p):
        nonlocal fees
        a,b = legs[k],legs["M"]

        def local():
            return (a.lots+b.lots, a.claim(market)+b.claim(market),cash[k]+cash["M"]+fees)

        old = local()
        a.fill(q,p,0)
        b.fill(-q,p,0)
        cash[k] -= fee(q,p)
        fees += fee(q,p)
        assert old==local() and cash[k]>=0

    def cells(label, generation):
        actual = [list(map(int,x)) for x in obs[label]]
        result = [[0,generation,0,0,0] for _ in range(2)]
        for i in owners:
            a = legs[i]
            key = a.entry-Q(cash[i],a.lots)
            assert key in (77,81)
            cell = result[shards[i]]
            cell[0] += 1
            cell[2] += a.lots
            cell[3] += a.lots*key
            cell[4] += cash[i]
        assert actual==result

    trade("A",n,120)
    for i in owners:
        market.price = 118 if i<count//2 else 122
        trade(i,1+i%2,market.price)
    audit()
    sweep = fees//4
    fees -= sweep
    vault -= sweep
    insurance += sweep
    assert insurance==int(obs["insurance"])
    # Other markets also use this vault. Hold their net allocation fixed.
    rest = int(obs["vault"])-vault
    assert rest>=0
    market.price = 90
    audit()
    cells("before",1)
    if name == "previous":
        cells("after",1)
        assert obs["held"]==1
        return

    def collect(owner):
        nonlocal pool
        a = legs[owner]
        prior = a.claim(market)-pool, cash[owner]+pool
        a.prepare(market)
        debit = min(cash[owner],-a.trading)
        assert debit>=0
        cash[owner] -= debit
        a.trading += debit
        pool += debit
        assert prior==(a.claim(market)-pool, cash[owner]+pool)

    if name=="release":
        for mark,label in [(90,"interim"), (88,"after")]:
            market.price=mark
            for i in owners:
                collect(i)
            audit()
            cells(label,1)
        assert obs["held"]==1 and int(obs["collected"])==pool
        assert -legs["A"].claim(market)>cash["A"]+min(insurance,cap)
        return
    market.price=88
    for i in owners:
        collect(i)
    audit()
    collect("A")
    debtor = legs["A"]
    debt = -debtor.claim(market)
    winner = legs["M"]
    gain = winner.claim(market)
    assert pool==int(obs["debit"]) and debt>insurance and gain==pool+debt
    assert not any(a.lots==-n for a in legs.values())
    # The old borrower closes at the mark with an admitted funded receiver.
    debtor.fill(-n,88,0)
    legs["R"].fill(n,88,0)
    assert debtor.trading==-debt and cash["R"]>=(88*n+9)//10
    draw = min(cap, insurance, debt)
    insurance -= draw
    vault += draw
    pool += draw
    formula = Q(pool,gain)
    award = gain*formula
    assert award.denominator==1 and award>0
    impairment = gain-award
    journal.extend([draw, -debt, impairment])
    debtor.trading = 0
    winner.entry = Q(88)
    winner.trading = int(award)
    assert [88,0,gain,award,0,0]==list(map(int,obs["book"]))
    assert draw==int(obs["partial"]) and obs["held"]==0
    cells("after",2)
    audit()
    trade("B",-2*n,88)
    assert winner.lots==0 and winner.trading==int(obs["paid"])==pool
    cash["M"] += pool
    winner.trading -= pool
    pool = 0
    audit()
    market.price=obs_mark=int(obs["mark"])
    assert obs_mark==96 and all(legs[i].entry==88 for i in owners)
    cells("after",2)
    audit()
    print(count, "holders, principal / debt / insurance / loss / award",
          principal, debt, draw, impairment, award, "other custody", rest)

def check_bank(label, count):
    raw = load(label)
    mode = "lazy" if label == "wide" else label
    report = raw["report"]
    assert report["mode"] == mode and raw["programs"]["clearing"] == HASH[mode]
    assert raw["validator_sha256"] == load("release")["validator_sha256"]
    assert {k:v for k,v in raw["programs"].items() if k != "clearing"} == {
        k:v for k,v in load("release")["programs"].items() if k != "clearing"}
    size = {"long118":count//2, "long122":count//2, "fund":count}
    errors = {"eligible claim blocked":(0,6020)}
    if mode=="release":
        size.update(collect90=count,collect88=count)
        errors["insurance still insufficient"] = (0,6037)
    elif mode=="previous":
        errors["GPR5 declines uncovered open rows"] = (0,6012)
    else:
        size.update(project=count-1)
        errors.update({
            "rollback entire loss seal": (1,6009),
            "old member must normalize before fill": (0,6023),
            "rollback duplicate projection pair": (1,6023),
            "refuse duplicate projection": (0,6023),
        })
        if count>=4096:
            errors["refuse mark outside certified band"] = (0,6012)
            errors["refuse incomplete debit cells"] = (0,6022)
        for phase in ("collect two loss cells and transfer","pay exclusive reserve before normalization",
                      "project first loss at frozen basis","maker closes while old rows untouched"):
            assert sum(r["label"]==phase and r["err"] is None for r in raw["lifecycle"]) == 1
    assert {k:r["n"] for k,r in raw["waves"].items()}==size
    assert sum(v["n"] for v in raw["rounds"])==sum(size.values())
    for r in raw["waves"].values():
        assert min(r["stages"][k] for k in ("admitted","assigned","worker")) >= r["n"]
        assert sum(r["workers"].values())==r["stages"]["assigned"]
        assert len(r["signature_digest"])==64 and r["total_cu"]>0
    steps=raw["lifecycle"]
    assert all(v["cu"]>0 and 0<v["writes"]<=v["keys"] and v["bytes"]>0 for v in steps)
    assert len({r["signature"] for r in steps})==len(steps)
    actual={r["label"]:(r["err"]["InstructionError"][0],r["err"]["InstructionError"][1]["Custom"])
            for r in steps if r["err"]}
    assert errors==actual and len(errors)==sum(r["err"] is not None for r in steps)
    financial(report, count)
    return report


def run():
    assert __debug__, "verification requires assertions"
    control = check_bank("release",1500)
    for label in ("previous","lazy"):
        other=check_bank(label,1500)
        for key in ("shards","before","principal","partial","vault","insurance","fee"):
            assert control[key]==other[key]
        if label=="lazy":
            for a,b in zip(control["after"],other["after"]):
                assert a[:1]+a[2:]==b[:1]+b[2:]
    check_bank("wide",4992)
    assert workloads.run()==load("workloads")
    assert partitions.run()==load("partitions")
    print("Matched signed summaries, individual positions, funding paths and partition experiments.")


if __name__=="__main__":
    run()
