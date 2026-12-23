"""Full scan of a fresh venue, independent of both the stripe design and the Rust planner.
Whole atoms suffice for the paired native books. One representative arrival order within
each wave is sufficient here because members have identical fills and disjoint balances.
"""
import json
from pathlib import Path
from fractions import Fraction

def replay(path):
    d = json.loads(Path(path).read_text())
    book = d["report"]
    n = book["count"]
    assert n >= 3 and n % 3 == 0
    # Per-account signed quantity, remaining cost, closed credit, and cash.
    q = [0]*(n+4)
    basis = q.copy()
    gain = q.copy()
    cash = q.copy()
    debtor, maker, backstop, fresh = n, n+1, n+2, n+3
    market, insurance, custody, held, fees, deposits = 120,1,0,0,0,0
    postings = []
    transitions = 0

    def audit():
        nonlocal transitions
        transitions += 1
        assert sum(q)==0
        assert min(cash)>=0 and held>=0 and fees>=0
        assert sum(cash)+held+fees==custody
        assert custody+insurance==deposits+1
        # Signed claim is affine in the mark. Sum coefficients independently.
        t=sum(q)*market-sum(basis)+sum(gain)
        assert t-held+sum(amount for _,amount in postings)==0

    def deposit(i,amount):
        nonlocal custody,deposits
        deposits+=amount
        custody+=amount
        cash[i]+=amount
        audit()

    def fill(i,delta):
        nonlocal fees
        fee=(abs(delta)*market*2+9999)//10000
        cash[i]-=fee
        fees+=fee
        for j,lots in ((i,delta),(maker,-delta)):
            # Each homogeneous opening wave has constant entry price. No reversal.
            if q[j]*lots<0:
                assert abs(lots)<=abs(q[j]) and basis[j]%q[j]==0
                entry=basis[j]//q[j]
                gain[j]+=lots*(entry-market)
                basis[j]+=entry*lots
            else:
                basis[j]+=market*lots
            q[j]+=lots
        audit()

    deposit(debtor,20*n-n//3+(120*n*2+9999)//10000)
    deposit(maker,60*n)
    deposit(backstop,30*n)
    deposit(fresh,42)
    for i in range(n):
        deposit(i,42)
    fill(debtor,n)
    for i in range(n):
        fill(i,-1)
    market=90
    audit()
    for i in range(n):
        fill(i,1)
    assert all(x==30 for x in gain[:n])
    assert q[maker]==-n and basis[maker]==-90*n
    assert all(d["waves"][name]["n"]==n for name in ("fund","open","realize"))
    sweep=fees//4
    fees-=sweep
    custody-=sweep
    insurance+=sweep
    audit()
    loss=basis[debtor]-q[debtor]*market
    deficit=loss-cash[debtor]
    assert int(book['deficit'])==deficit and int(book["principal"])==cash[debtor]
    assert int(book["before"])-int(book["custody"])==30*n+42*n-sweep
    if not book["pilot"]:
        assert d['lifecycle'][-1]['err']['InstructionError']==[0,{'Custom':6037}]
        return dict(audited_states=transitions,deficit=deficit,remaining_exposure=q[debtor],status="pending")
    p=book["proof"]
    assert int(p["beforeInsurance"])==insurance
    # The exposure transfer is real and the opposite side is unchanged.
    q[backstop]=q[debtor]
    basis[backstop]=market*q[backstop]
    q[debtor]=basis[debtor]=0
    held+=cash[debtor]
    cash[debtor]=0
    gain[debtor]=-deficit
    audit()
    draw=min(deficit,insurance,n//3)
    held+=draw
    custody+=draw
    insurance-=draw
    postings.append(("insurance_draw",draw))
    audit()
    assert int(p["afterInsurance"])==insurance
    gross=sum(max(0,x) for x in gain)
    face=gain.copy()
    postings.append(("write_off",gain[debtor]))
    gain[debtor]=0
    for i in range(n):
        amount=Fraction(face[i]*held,gross)
        assert amount.denominator==1
        gain[i]=int(amount)
        postings.append(("impair",face[i]-gain[i]))
    audit()
    assert list(map(int,p["sealed"]))==[x*10**12 for x in (gross,held,held,gross,gross-held)]
    assert int(p["post"]["settlementAtoms"])-int(p["pre"]["settlementAtoms"])==held
    assert int(p["pre"]["activeAtoms"])-int(p["post"]["activeAtoms"])==int(book["principal"])
    fill(fresh,1)
    assert d["waves"]["redeem"]["n"]==n
    for i in reversed(range(n)):
        held-=gain[i]
        cash[i]+=gain[i]
        gain[i]=0
        assert cash[i]==60
        audit()
    assert held==0 and sum(gain)==0
    # The fresh fill has a newly pending fee, still included in posted active cash.
    assert int(p["after"]["activeAtoms"])-int(p["post"]["activeAtoms"])==20*n
    assert int(p["after"]["settlementAtoms"])==int(p["pre"]["settlementAtoms"])
    return dict(audited_states=transitions,draw=draw,extinguished=deficit-draw,creditors=n,final_held=held,
                transferred=q[backstop],net_quantity=sum(q),postings=sum(x for _,x in postings))

if __name__=='__main__':
    folder=Path(__file__).parent/'evidence'
    print(json.dumps({name:replay(folder/(name+'.json')) for name in ['control','pilot']},indent=2))
