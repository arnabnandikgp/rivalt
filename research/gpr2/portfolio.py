"""Two overlapping markets, prior entitlements and already-closed debt.
Scenario oracle only. No authority to assign a cross leg or to spend on chain.
The inputs are whole atoms, except for a protected outstanding receipt.
"""
from itertools import permutations
from random import Random
from subprocess import check_output
import json

U=10**12
seed=140014
rng=Random(seed)
queries=[]
expected=[]
def compare(vector, result):
    queries.append(" ".join(map(str,vector)))
    expected.append(" ".join(map(str,result)))

def scenario(cash, dues, isolated, opening, funds, caps, old):
    # The previously sealed GPR right is a fully backed obligation C. A
    # separate old receipt has released 10, owes -0.4 and drew 1. Its refund
    # is 0.6 and 10.4 is usable for the prior matching 10.4 of creditors.
    # Include those matching creditors in THIS cohort.
    paid=[min(dues[0],cash),min(dues[1],max(0,cash-dues[0]))]
    ending=cash-sum(paid)
    compare([2,cash,dues[0]*U,dues[1]*U],
            [ending,paid[0]*U,paid[1]*U,0,(paid[0]-dues[0])*U,(paid[1]-dues[1])*U])
    assert ending>=0
    book=[]
    for i in range(2):
        prior=old[i]*U
        receipt_equity=-4*U//10
        refund=6*U//10
        eligible=[dues[i]*U,isolated[i]*U,opening[i]*U,104*U//10]
        S=(opening[i]+11)*U+prior
        X=U
        O=prior+receipt_equity
        A=S-prior-refund
        debts=[dues[i]*U,isolated[i]*U]
        def audit(face):
            assert face-sum(debts)+O-S+X==0
            assert S==A+prior+refund
        G=sum(eligible)
        audit(G)
        debts[0]-=paid[i]*U
        S+=paid[i]*U
        A+=paid[i]*U
        audit(G)
        D=sum(debts)
        contribution=min(funds[i],caps[i],D//U)
        # Authorized injections are hypothetical. No debt is pre-credited.
        A+=contribution*U
        S+=contribution*U
        X+=contribution*U
        audit(G)
        compare([1,A,D,X+O-(S-A)],[G])
        # Either debtor may first receive the approved insurance allocation.
        # Neither order may change total eligible cash or the recovery ratio.
        for order in permutations([0,1]):
            left=contribution*U
            residual=debts.copy()
            for j in order:
                use=min(residual[j],left)
                residual[j]-=use
                left-=use
            assert left==0 and sum(residual)==G-A
        loss=G-A
        debts=[0,0]
        X-=D
        X+=loss
        audit(G-loss)
        awards=[a*A//G for a in eligible]
        dust=A-sum(awards)
        assert 0<=dust<len(eligible)
        for f,v in zip(eligible,awards):
            compare([0,f,A,G],[v])
        # The old claimant can take its previously reserved cash, independent
        # of the new generation. Materializing the old debtor and retaining
        # the source refund leaves the current owner allocation unchanged.
        O-=prior
        S-=prior
        prior=0
        audit(sum(awards)+dust)
        O-=receipt_equity
        X+=receipt_equity
        audit(sum(awards)+dust)
        assert X==refund
        book.append([G,A,D,contribution*U,loss,dust])
    # Both draw only on their own market. No fee or other owner's free cash
    # is available. The funded cash of a third market is an untouched addend.
    before=cash+sum(opening)+22+sum(old)+sum(funds)+37
    after=ending+sum(funds)-sum(x[3]//U for x in book)+sum(old)+37
    after=after*U+sum(x[1]+6*U//10 for x in book)
    assert before*U==after
    return dict(collection=paid,cash=ending,markets=book)

directed=scenario(60,[50,50],[0,10],[0,0],[5,30],[5,12],[10,40])
assert [m[4]//U for m in directed["markets"]]==[0,38]
def pair():return [rng.randrange(81),rng.randrange(81)]
for _ in range(2000):
    scenario(rng.randrange(121),pair(),pair(),pair(),pair(),pair(),pair())
actual=check_output(["target/debug/check"],input="\n".join(queries)+"\n",text=True).splitlines()
assert actual==expected
print(json.dumps(dict(seed=seed,books=2001,rust_comparisons=len(actual),
    fields=["G","A","D","insurance","impairment","dust"],example=directed),indent=2))
