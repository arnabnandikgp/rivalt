"""Recompute economics, membership, population and scheduler summary checks."""
import json
from pathlib import Path

import books
import locks
import stress

folder = Path(__file__).resolve().parent / "evidence"


def load(name):
    return json.loads((folder/(name+".json")).read_text())


def check_bank(name, n, waves):
    raw=load(name)
    assert {k:w["n"] for k,w in raw["waves"].items()}==waves
    lifecycle=raw["lifecycle"]
    assert len(set(x["signature"] for x in lifecycle))==len(lifecycle)
    for x in lifecycle:
        assert x["cu"]>0 and 0<x["writes"]<=x["keys"] and x["bytes"]>0
    for v in raw["waves"].values():
        assert min(v["stages"][s] for s in ["admitted","assigned","worker"])>=v["n"]
        assert sum(v["workers"].values())==v["stages"]["assigned"]
        assert len(v["signature_digest"])==64
    failures = {x["label"]:x["err"]["InstructionError"][1]["Custom"]
                for x in lifecycle if x["err"]}
    assert failures["eligible claim blocked"]==6020
    if name=="history":
        for k in ["cross row remains outside isolated proof","keep receipt and cross obligations separate"]:
            assert failures[k]==6012
        for i,rec in enumerate([raw["report"],raw["report"]["secondary"]]):
            assert (rec["id"],int(rec["borrowerLots"]),int(rec["receiverLots"]),
                    rec["hold"],rec["protected"])==(14+i,3,0,1,not i)
        assert any(x["label"]=="retire historical reserve" and x["err"] is None for x in lifecycle)
        return
    obs=raw["report"]
    kind=obs.get("kind","control")
    ref=books.expected(kind,n)
    assert int(obs["principal"])==ref["principal"]
    if kind=="control":
        assert not obs["pilot"] and int(obs["count"])==n and int(obs["cutoff"])==89
        assert int(obs["deficit"])==ref["unresolved"]
        assert int(obs["deficit"])-int(obs["partial"])==ref["deficit_after_capacity"]
        assert failures["ordinary insurance insufficient"]==6037
        return
    assert int(obs["n"])==ref["n"] and int(obs["partial"])==ref["draw"]
    post,pre = obs["post"],obs["pre"]
    assert int(post["settlementAtoms"])-int(pre["settlementAtoms"])==ref["terms"][0][3]
    assert int(pre["activeAtoms"])-int(post["activeAtoms"])==ref["terms"][0][3]-ref["draw"]
    assert sum(ref["journal"])==0
    end=obs["end"] if kind=="stack" else [obs["end"]]
    assert [list(map(int,x)) for x in end]==[t+[0,0] for t in ref["terms"]]
    if kind=="stack":
        assert failures["rollback cut and insurance transfer"]==6009
        assert failures["rollback G1 during G2"]==6020
        assert failures["require prior receiver in census"]==6012
        assert failures["flat owner must present latest receipt"]==6034
        assert failures["no partial withdrawal of combined award"]==6012
        assert int(obs["sweptAgain"])+int(obs["beforeInsurance"])-ref["draw"]==ref["insurance"]
        assert int(obs["makerCash"])==ref["maker_cash"] and ref["maker_lots"]==0
        assert int(obs["locked"])==2*int(obs["halfLocked"])==41*n//2
        assert int(obs["per"])==15 and ref["held"]==0
        assert [list(map(int,x)) for x in obs["books"]]==[
            ref["terms"][0]+[30*n,15*n],ref["terms"][1]+[0,0]]
    else:
        assert kind=="hybrid"
        assert failures["reserved member cannot be skipped"]==6012
        assert failures["require both short shards"]==6022
        assert failures["cannot double count grouped member"]==6012
        assert failures["rollback group and exact rows"]==6009
        assert failures["require projection before trade"]==failures["no repeated assignment"]==6023
        assert int(obs["held"])==ref["held"] and int(obs["makerLots"])==ref["maker_lots"]
        assert list(map(int,obs["book"]))==ref["terms"][0]+[48*n,24*n]
        assert len(obs["shards"])==n and set(obs["shards"])=={"0","1"}
        before,after = (list(map(lambda cell:list(map(int,cell)),obs[k])) for k in ["before","after"])
        # The high-entry short joins one of the two cells when reindexed.
        # Recompute both cells from member keys rather than applying a sum delta.
        for s in range(2):
            members=[(1+i%2,118 if i<n//2 else 122,41) for i,slot in enumerate(obs["shards"]) if int(slot)==s]
            def cell(rows,epoch):
                total=sum(q for q,_,_ in rows)
                cash=sum(c for _,_,c in rows)
                value=sum(q*(e if epoch==1 else (88+e)//2) for q,e,_ in rows)
                return [len(rows),epoch,-total,-value-cash,cash]
            assert before[s]==cell(members,1)
            joined=after[s][0]-len(members)
            assert joined in (0,1)
            assert after[s]==cell(members+[(1,154,56)]*joined,2)
        assert sum(x[0] for x in after)==n+1
    print(name,ref)


def main():
    check_bank("baseline",4992,dict(fund=4992,open=4992,realize=4992))
    check_bank("overlap",4992,dict(fund=4992,open=4992,realize=4992,redeem=4991))
    check_bank("hybrid",1500,dict(fund=1500,entry118=750,entry122=750,assign=1499))
    check_bank("history",3,dict(fund=6,open=6,realize=6))
    runs=[load(k) for k in ("baseline","overlap","hybrid","history")]
    assert len({r["validator_sha256"] for r in runs})==1
    assert len({r["validator"] for r in runs})==1
    assert runs[0]["programs"]["clearing"]=="aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae"
    assert runs[1]["programs"]["clearing"]=="83f4991ce1e678231012871ef1492f8d08703021050b50b1a70696ab57cc24cd"
    assert len({r["programs"]["clearing"] for r in runs[1:]})==1
    assert runs[0]["programs"]["clearing"]!=runs[1]["programs"]["clearing"]
    for name in ["maker-a","maker-b","timed-oracle"]:
        assert len({r["programs"][name] for r in runs})==1
    assert locks.replay()==load("locks")
    report=stress.run()
    assert report==load("stress")
    pending = [r for r in report["books"] if r["release"]=="pending"]
    assert len(pending)==22
    assert all(r["over_64"] and r["other_cash_debits"] > 64 for r in pending)
    assert min(r["repriced_cash_debits"] for r in pending)==252
    print("Independent replay, projected risk cells, host comparisons and signed bank summaries agree.")


if __name__=="__main__":
    main()
