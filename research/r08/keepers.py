"""Deterministic operating model, not a validator or a replacement for the signed queue."""
from collections import Counter, defaultdict
from dataclasses import dataclass
from itertools import product
import json


@dataclass(frozen=True)
class Job:
    name: str
    release: int
    due: int
    accounts: str
    after: tuple = ()


def workload(same_lane, pressure):
    # A has a recorded incident. B has independent books and one shared vault.
    # Dependencies are conservative until finalized history confirms the original.
    jobs=[Job("restore_A",0,6,"A L R"),
          Job("reconcile_A",0,9,"A R",("restore_A",)),
          Job("pay_A",0,12,"A L T",("reconcile_A",)),
          Job("withdraw_A",0,15,"T L V",("pay_A",))]
    for i in range(pressure):
        lane=0 if same_lane else i%3
        jobs.append(Job(f"order_{i}",i//4,6+i//4,f"M{lane} U{i}"))
    jobs.extend([Job("refresh_B",0,1,"B"),
                 Job("finalize_B",0,3,"B F",("refresh_B",)),
                 Job("take_B",1,5,"B S L",("finalize_B",)),
                 Job("collect_B",1,8,"B L",("take_B",)),
                 Job("pay_B",1,11,"B L W",("collect_B",)),
                 Job("withdraw_B",1,14,"W L V",("pay_B",)),
                 Job("receipt",2,10,"P L"),
                 Job("cancel",1,4,"J")])
    return jobs


def run(rule,jobs,ready,limit,interruption,ack):
    # Unknown confirmations retain the same original. No second logical action
    # is planned while it is pending. All landed transactions here succeed.
    sent={}
    known={}
    encounters=late=0
    end=32
    index={j.name:i for i,j in enumerate(jobs)}
    for tick in range(end):
        if interruption and tick in (2,3,4):
            continue
        for key,t in sent.items():
            lag=ack if key in ("finalize_B","restore_A","pay_B") else 1
            if key not in known and tick>=t+lag:
                known[key]=tick
        remaining=[j for j in jobs if j.name not in known and j.release<=tick]
        if rule=="critical":
            # Post-hoc alternative. Meet urgent prerequisites first, then preserve
            # arrival order between other actionable jobs.
            urgent={"refresh_B","finalize_B","take_B","cancel"}
            remaining.sort(key=lambda j:(j.name not in urgent,
                                         j.due if j.name in urgent else j.release,index[j.name]))
        elif rule=="deadlines":
            remaining.sort(key=lambda j:(j.due,j.release,index[j.name]))
        else:
            remaining.sort(key=lambda j:(j.release,index[j.name]))
        active=set()
        capacity=limit
        for job in remaining:
            if not capacity:
                break
            possible=(job.name not in sent and all(dep in known for dep in job.after)
                      and (job.name!="restore_A" or tick>=ready))
            if not possible:
                if rule=="fifo":
                    break
                continue
            keys=set(job.accounts.split())
            if active & keys:
                encounters+=1
                if rule=="fifo":
                    break
                continue
            assert job.name not in sent
            active.update(keys)
            sent[job.name]=tick
            capacity-=1
            late+=int(tick>job.due)
    assert all(dep in known and known[dep]<=t for job in jobs if (t:=sent.get(job.name)) is not None
               for dep in job.after)
    assert len(known)<=len(sent)
    assert all(known[name]-sent[name]>=(ack if name in ("finalize_B","restore_A","pay_B") else 1)
               for name in known)
    for t in set(sent.values()):
        batch=[j for j in jobs if sent.get(j.name)==t]
        keys=[k for j in batch for k in j.accounts.split()]
        assert len(batch)<=limit and len(keys)==len(set(keys))
    assert ready<end or not any(name.endswith("_A") for name in sent)
    w=known.get("withdraw_B")
    return dict(requested=len(jobs),landed=len(sent),late=late,on_time=len(sent)-late,
                confirmed=len(known),unknown=len(sent)-len(known),
                delayed_ack_submissions=sum(name in sent and ack>1 for name in ("finalize_B","restore_A","pay_B")),
                conflicts=encounters,critical_on_time=sum(sent.get(n,end)<=d for n,d in
                                                         (("finalize_B",3),("take_B",5),("cancel",4))),
                independent_withdrawals=int(w is not None),independent_by_14=int(w is not None and w<=14),
                independent_wait_capped=end if w is None else w,
                affected_withdrawals=int("withdraw_A" in known),
                unresolved=len(jobs)-len(known)),dict(sent=sent,known=known)


def main():
    groups=defaultdict(Counter)
    exhibits={}
    for args in product((False,True),(3,12,24),(0,4,12,100),(1,2,3),(False,True),(1,5)):
        same,p,ready,limit,stop,ack=args
        jobs=workload(same,p)
        outcomes={}
        for rule in ("fifo","ready","deadlines","critical"):
            measure,times=run(rule,jobs,ready,limit,stop,ack)
            outcomes[rule]=dict(measure=measure,times=times)
            for g in ("all","blocked" if ready==100 else "recoverable",
                      "one_lane" if same else "three_lanes","interrupted" if stop else "continuous"):
                groups[g+"."+rule].update(measure)
                groups[g+"."+rule]["trials"]+=1
        a,b=outcomes["ready"]["measure"],outcomes["deadlines"]["measure"]
        if b["critical_on_time"]>a["critical_on_time"]:
            exhibits.setdefault("deadline_gain",dict(inputs=args,results=outcomes))
        if b["on_time"]<a["on_time"]:
            exhibits.setdefault("deadline_cost",dict(inputs=args,results=outcomes))
        if ready==100 and ack==5 and stop and limit==2 and p==12:
            exhibits.setdefault("blocked",dict(inputs=args,results=outcomes))
    assert groups["blocked.fifo"]["independent_withdrawals"]==0
    print(json.dumps(dict(groups=groups,examples=exhibits),sort_keys=True,indent=2))


if __name__=="__main__":
    main()
