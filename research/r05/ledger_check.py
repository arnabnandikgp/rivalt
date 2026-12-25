"""Use existing exact financial transitions. Overlay only the experimental release decision."""
from copy import deepcopy
from itertools import product
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "tests/reference"))
from ledger import Leg, Rejected, SCALE as S, require
from test_adl import AuthorizedPairLedger


class Lab(AuthorizedPairLedger):
    # Keep original detection evidence and revision in the audited ledger.
    # The overlay supplies the current policy for actions after reconciliation.
    released = False

    def market_restricted(self, mid):
        return super().market_restricted(mid) and not (mid == 1 and self.released)

    def _apply(self, op, args):
        if op=="record_default" and self.released:
            # The base ledger keeps only pending cases. Preserve the completed
            # case separately before invoking normal detection atomically again.
            m=self.markets[1]
            require(len(self.default_evidence)==1 and not self.resolution_cases, "history")
            self.prior_case=self.default_evidence.pop()
            require(self.prior_case[2:4]==(m.default_epoch,m.policy_revision),"history")
            m.policy_revision += 1
            m.restricted = False
            self.released = False
        if op != "reconcile":
            return super()._apply(op, args)
        roster, = args
        m = self.markets[1]
        require(m.restricted and not self.released, "not pending")
        people = [k for k, a in self.accounts.items() if a.isolated_market == 1]
        require(sorted(roster) == sorted(people) and len(people) <= 24, "roster")
        require(not any(1 in a.legs and k not in people for k, a in self.accounts.items()), "cross")
        face = 0
        for k in roster:
            a = self.accounts[k]
            p = a.legs.get(1, Leg())
            value = p.claim(m)
            require(not p.lots and value >= 0 and value % S == 0, "open or debt")
            require(not a.reserved and not self.lane_fractions.get(k, 0), "obligations")
            face += value
        require(not m.dust and not m.pool_fraction and not self.held_for_insurance(1)
                and face == m.pool*S, "funding")
        require(m.insurance_funded > 0 and self.gross_draws(1, m.funding_epoch) < m.insurance_limit,
                "no headroom")
        cap = self.backstops["R"]
        require(cap["exit_time"] is None and cap["limit"] >= 1 and not cap["reserved_base"]
                and self.accounts["R"].cash >= (m.price*1000+10000*S-1)//(10000*S)+cap["stress"],
                "receiver")
        self.released = True


def refuse(w, reason, *action):
    old = deepcopy(w.__dict__)
    try:
        w.apply(*action)
    except Rejected as err:
        assert reason in str(err) and old == w.__dict__, (reason, str(err))
        w.audit()
        return
    raise AssertionError(action)


def actor(w, k, value):
    w.apply("create_isolated", k, 1)
    w.apply("deposit", k, value)


def standby(w):
    w.apply("deposit", "sponsor", 120)
    w.apply("commit_backstop", "sponsor", "sponsor", "R", 1, 120, 1, 2, 600)


def native(arm):
    w = Lab({1: 1000*S})
    w.apply("configure_exposure_budget", 1, 1, 0)
    w.apply("insurance_top_up", 1, 1)
    w.apply("set_initial_insurance_limit", 1, 500)
    w.markets[1].maker_stress_bps = 200
    for k, amount in zip("ABC", [101,111,111]):
        actor(w,k,amount)
    w.apply("deposit", "LP", 1500)
    w.apply("commit_maker_lane", "LP", "LP", "M", 1, 1500, 1, 0)
    roster = list("ABCM")
    rows = []
    returned = 0

    def row(label):
        w.audit()
        m = w.markets[1]
        legs = [w.accounts[k].legs.get(1, Leg()) for k in roster]
        rows.append(dict(label=label, status=int(w.market_restricted(1)), epoch=m.default_epoch,
                         revision=m.policy_revision + int(w.released), lots=[x.lots for x in legs],
                         claims=[x.claim(m)//S for x in legs], cash=[w.accounts[k].cash for k in roster],
                         pool=m.pool, pending=m.fees, returned=returned))

    w.apply("fill","A","M",1,1,1000*S,2)
    w.apply("fill","B","M",1,-1,1000*S,2)
    w.apply("mark",1,880*S,0)
    row("gap")
    w.apply("record_default","A",1)
    row("pending")
    w.apply("authorized_full_pair",1,"A","B")
    row("pair closed")
    refuse(w,"default gate","pay","B",1,100,100)
    w.apply("configure_exposure_budget",1,2,0)
    standby(w)
    roster.append("R")
    row("capacity restored")
    if arm == "control":
        refuse(w,"default gate","pay","B",1,100,100)
        row("still held")
    else:
        refuse(w,"roster","reconcile",roster[:-1])
        refuse(w,"roster","reconcile",roster[:-1]+["A"])
        row("unchanged")
        w.apply("reconcile",roster)
        row("reopened")
        refuse(w,"not pending","reconcile",roster)
        w.apply("pay","B",1,100,100)
        row("paid")
        w.apply("withdraw","B",100)
        returned = 100
        row("withdrawn")
        w.apply("fill","C","M",1,1,880*S,2)
        w.apply("fill","B","M",1,-1,880*S,2)
        row("new trade")
        if arm=="repeat":
            w.apply("mark",1,870*S,0)
            w.apply("fill","B","M",1,1,870*S,2)
            w.apply("fill","C","M",1,-1,870*S,2)
            row("solvent close")
            refuse(w,"nonnegative isolated equity","record_default","C",1)
            refuse(w,"insufficient eligible pool","pay","B",1,10,10)
            w.apply("collect","C")
            w.apply("pay","B",1,10,10)
            w.apply("withdraw","B",10)
            returned += 10
            row("solvent withdrawn")
            w.apply("mark",1,880*S,0)
            w.apply("fill","C","M",1,1,880*S,2)
            w.apply("fill","B","M",1,-1,880*S,2)
            w.apply("mark",1,760*S,0)
            w.apply("record_default","C",1)
            assert w.prior_case[2:]==(1,2,"A",20*S)
            row("second pending")
            w.apply("authorized_full_pair",1,"C","B")
            row("second closed")
            w.apply("reconcile",roster)
            row("second reopened")
            w.apply("pay","B",1,98,98)
            row("second paid")
    return rows


def rescue():
    w = Lab({1: 200*S})
    w.apply("configure_exposure_budget",1,2,0)
    w.apply("insurance_top_up",1,1)
    w.apply("set_initial_insurance_limit",1,500)
    w.markets[1].maker_stress_bps = 200
    for k, amount in zip("ABC", [102,100,102]):
        actor(w,k,amount)
    w.apply("deposit","LP",80)
    w.apply("commit_maker_lane","LP","LP","M",1,80,2,0)
    roster = list("ABCM")
    rows = []

    def row(label):
        w.audit()
        m = w.markets[1]
        legs = [w.accounts[k].legs.get(1,Leg()) for k in roster]
        # Native guardian escalation increments the revision once before either close.
        # The reference keeps the original evidence, and models one restricted status.
        rows.append(dict(label=label, status=2*int(w.market_restricted(1)), epoch=m.default_epoch,
                         revision=m.policy_revision + int(m.restricted) + int(w.released),
                         prepared=len(roster), lots=[x.lots for x in legs[:5]],
                         claims=[x.claim(m)//S for x in legs[:5]],
                         cash=[w.accounts[k].cash for k in roster[:5]], pool=m.pool,
                         pending=m.fees, ins=m.insurance_funded, draw=w.gross_draws(1,m.funding_epoch)))

    for k in "AC":
        w.apply("fill",k,"M",1,1,200*S,2)
    w.apply("mark",1,250*S,0)
    row("gap")
    w.apply("record_default","M",1)
    row("recovery")
    for k in "AC":
        w.apply("fill",k,"M",1,-1,250*S,2)
    row("flat")
    w.apply("collect","M")
    row("collected")
    for k in "AC":
        refuse(w,"default gate","pay",k,1,50,50)
    w.apply("insurance_top_up",1,18)
    refuse(w,"no full funded","reserve_insurance",1,1,"M",20*S)
    row("nineteen")
    w.apply("insurance_top_up",1,1)
    w.apply_atomic([("reserve_insurance",1,1,"M",20*S),
                    ("writeoff_flat",1,1,"M"), ("settle_insurance",1,1,"M")])
    row("insured")
    w.apply("configure_exposure_budget",1,3,0)
    standby(w)
    roster.append("R")
    refuse(w,"no headroom","reconcile",roster)
    w.apply("insurance_top_up",1,1)
    for i in range(19):
        roster.append(f"empty{i}")
        w.apply("create_isolated",roster[-1],1)
    row("restored")
    over = deepcopy(w)
    over.apply("create_isolated","extra",1)
    refuse(over,"roster","reconcile",roster+["extra"])
    w.apply("reconcile",roster)
    row("reopened")
    for k in "CA":
        w.apply("pay",k,1,50,50)
        row("paid "+k)
    return rows


def competing(reversed_order, early, cover, outside):
    # Single two-lot loss (A12), or one solvent and one insolvent vintage.
    w = Lab({1:100*S})
    w.apply("configure_exposure_budget",1,1,0)
    w.apply("set_initial_insurance_limit",1,100)
    if cover:
        w.apply("insurance_top_up",1,cover)
    if outside:
        w.apply("deposit","outside",outside)
    for name in "AB":
        actor(w,name,100)
    path = [("D",80,150)] if early is None else [("X",50,125),("D",30,150)]
    for debtor, cash, final in path:
        actor(w,debtor,cash)
        for k in "AB":
            w.apply("fill",k,debtor,1,1,w.markets[1].price,0)
        w.apply("mark",1,final*S,0)
        if early is None:
            w.apply("record_default","D",1)
            for k in "AB":
                refuse(w,"full opposite","authorized_full_pair",1,"D",k)
        for k in "AB":
            w.apply("fill",k,debtor,1,-1,final*S,0)
        if debtor == "X":
            w.apply("collect","X")
    if early is not None:
        if early:
            w.apply("pay",early,1,50,50)
        w.apply("record_default","D",1)
    w.apply("collect","D")
    if outside:
        w.apply("withdraw","outside",outside)
    standby(w)
    roster = [k for k,a in w.accounts.items() if a.isolated_market == 1]
    claims = [w.accounts[k].legs[1].claim(w.markets[1])//S for k in "AB"]
    pool = w.markets[1].pool
    assert sum(claims)-pool == 20
    for k in ("BA" if reversed_order else "AB"):
        refuse(w,"default gate","pay",k,1,50,1)
    refuse(w,"open or debt","reconcile",roster)
    if cover < 20:
        refuse(w,"no full funded","reserve_insurance",1,1,"D",20*S)
    else:
        w.apply_atomic([("reserve_insurance",1,1,"D",20*S),
                        ("writeoff_flat",1,1,"D"), ("settle_insurance",1,1,"D")])
        assert w.markets[1].pool == sum(claims)
        if cover == 20:
            refuse(w,"no headroom","reconcile",roster)
        else:
            w.apply("reconcile",roster)
            for k in ("BA" if reversed_order else "AB"):
                if claims["AB".index(k)]:
                    w.apply("pay",k,1,50,50)
            assert w.markets[1].pool == 0
            for k in "AB":
                assert w.accounts[k].cash == 150
                w.apply("withdraw",k,50)
    return dict(before=claims,initial_pool=pool,unresolved_debt=0 if cover>=20 else 20,
                cash_needed=max(0,20-cover),drawn=cover-w.markets[1].insurance_funded,
                final_pool=w.markets[1].pool,reopened=w.released)


def larger_opposite():
    w=Lab({1:100*S})
    for k,cash in (("D",80),("X",100),("B",100)):
        actor(w,k,cash)
    w.apply("fill","B","D",1,2,100*S,0)
    w.apply("fill","B","X",1,1,100*S,0)
    w.apply("mark",1,150*S,0)
    w.apply("record_default","D",1)
    refuse(w,"full opposite","authorized_full_pair",1,"D","B")
    w.audit()
    return {k:dict(lots=a.legs[1].lots,claim=a.legs[1].claim(w.markets[1])//S,
                   cash=a.cash,equity=w.health(k)[0]//S) for k,a in w.accounts.items()}


def main():
    rows = {}
    for arm in ("control","candidate","repeat"):
        rows[arm] = native(arm)
    rows["rescue"] = rescue()
    books = []
    for early,cover in product((None,"","A","B"),(0,19,20,21)):
        results = [competing(reverse,early,cover,outside)
                   for reverse,outside in product((False,True),(0,1_000_000))]
        assert results.count(results[0]) == 4
        books.append(dict(prepaid=early,cover=cover,**results[0]))
    print(json.dumps(dict(native=rows,larger=larger_opposite(),books=books,runs=len(books)*4),indent=2,sort_keys=True))


if __name__=="__main__":
    main()
