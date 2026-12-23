"""Matched synthetic cutoff books. Native release Rust math vs independent legs.

No inferred transactions. The rational oracle answers an accounting question
after the release remedy screen, never authorizes a real payout or a new ADL.
"""
from collections import Counter
from fractions import Fraction as Q
from pathlib import Path
from random import Random
import json
import subprocess

from books import Leg, Market, fee


# Observation -> execution. Exactly one signed side deliberately exposed per market.
# Compare the same book including the same set of makers for every remedy.
def scenarios():
    # name, observed mark, mark, final F, target side, lot size, funded cap,
    # used allowance, free receiver, outstanding commitment, insurance topup
    return [
        ("rebound", 88, 119, 0, 1, 23, 90, 0, 1, 0, 50),
        ("insured", 87, 90, 1, 1, 23, 900, 0, 1, 0, 500),
        ("exact_pair", 90, 88, 0, 1, 1, 0, 0, 0, 0, 0),
        ("crash", 90, 88, 0, 1, 23, 90, 0, 1, 0, 50),
        ("short_squeeze", 148, 154, 0, -1, 23, 90, 0, 1, 0, 50),
        ("shorts_pay", 89, 86, -2, 1, 23, 90, 0, 1, 0, 50),
        ("longs_pay", 90, 88, 2, 1, 23, 900, 0, 1, 0, 0),
        ("cap_spent", 90, 88, 0, 1, 23, 90, 90, 1, 0, 500),
        ("no_capacity", 90, 88, 0, 1, 23, 90, 0, 0, 0, 50),
        ("reserved", 90, 88, 0, 1, 23, 90, 0, 1, 1, 50),
    ]


def book(total, mid, makers, spec):
    name, observation, mark, index, side, size, cap, used, room, encumbered, topup = spec
    n = total // 3
    rng = Random(total*100+mid)
    rows, inputs = [], []
    lanes = [[Leg(), 0] for _ in range(makers)]
    paid = 0
    for i in range(n):
        lane = rng.randrange(makers) if i else 0
        entry = [120,118,122,124][lane%4]
        q = rng.choice([-2,-1,1,2]) if i else side*size
        cash = (50 + (i*7+mid)%27 if i else 16)*abs(q)
        leg, (other, _) = Leg(), lanes[lane]
        m = Market(entry)
        before = (other.lots, other.claim(m))
        leg.fill(q,entry,0)
        other.fill(-q,entry,0)
        assert (leg.lots+other.lots, leg.claim(m)+other.claim(m)) == before
        lanes[lane][1] += 80*abs(q)
        paid += fee(q,entry)
        inputs.extend([lane,q,entry,cash])
        rows.append((leg,cash))
    rows.extend(lanes)
    m = Market(mark)
    m.index = index
    assert sum(p.lots for p,_ in rows) == 0
    assert sum(p.claim(m) for p,_ in rows) == 0
    assert side*(observation-120)+16 < 0
    original = sum(c for _,c in rows)
    vault = original+paid
    protocol = paid-paid//4
    insured = topup + paid//4
    assert original+protocol+insured == vault+topup
    distressed = rows[0][0]
    equity = int(distressed.claim(m))+rows[0][1]
    gap = max(-equity,0)
    offers = sum(1 for p,_ in rows[1:] if gap and p.lots==-side*size and
                 p.open_pnl(mark)>=gap and p.claim(m)>=gap)
    receiver_ok = room and not encumbered and 20*equity <= size*mark
    draw = min(gap,insured,cap-used)
    live = certified = reviewed = 0
    payers = changed = 0
    face, debit, cash_after = [], [], []
    for i,(p,c) in enumerate(rows):
        gain, funding = int(p.open_pnl(mark)),p.pending(index)
        assert gain+funding == p.claim(m)
        # Funding due before an open gain. On a losing leg recognize and
        # net the realized loss and any funding credit before collection.
        paid_in = min(c,max(0,-funding,-gain-funding))
        balance = gain+funding+paid_in
        assert balance == (-gap if i==0 and gap else max(balance,0))
        face.append(max(balance,0))
        debit.append(paid_in)
        cash_after.append(c-paid_in)
        if i and p.lots:
            prior_loss = min(c,max(0,-funding,-int(p.open_pnl(observation))-funding))
            payers += int(paid_in>0)
            changed += int(prior_loss != paid_in)
            assert (c+gain+funding)*20 > abs(p.lots)*mark
            live += 1
            # Optimistic upper bound. Ignore ratio, census, shard and
            # policy gates, but require the member, price and key bounds.
            if (not index and size>2 and mark<=88 and not mark%2 and p.lots in (-2,-1)
                    and p.entry>=100 and p.lots*p.entry%2==0
                    and p.entry+Q(c,-p.lots)<180):
                certified += 1
            else:
                reviewed += 1
    g, collected = sum(face),sum(debit)
    assert g == collected+gap and live == certified+reviewed
    wire = [n,makers,mark,index,room,encumbered,cap,used,topup]+inputs
    expected = [paid,gap,offers,collected,g,gap,draw,int(receiver_ok)]
    if not gap:
        assert equity*20 > size*mark
        result = "recovered"
    elif encumbered:
        result = "obligations"
    elif receiver_ok and draw==gap:
        result = "insured"
    elif offers:
        result = "full_pair"
    elif not room:
        result = "no_receiver"
    else:
        result = "pending"
    r = dict(scenario=name,market=["BTC","ETH","SOL"][mid],traders=n,makers=makers,
             gap=gap,full_pair_candidates=offers,available_draw=draw,release=result,
             open_others=live,group_upper_bound=certified,individual_lower_bound=reviewed)
    if result=="pending":
        assert receiver_ok and not offers and draw<gap and not encumbered
        held = collected+draw
        rights = [Q(v*held,g) for v in face]
        assert sum(rights) == held
        assert sum(cash_after)+held+protocol+insured-draw == vault+topup
        # Event postings independently measured in each category.
        impairment = sum(v-a for v,a in zip(face,rights))
        journal = draw-gap+impairment
        assert sum(rights)-held+journal==0 and impairment==gap-draw
        assert sum(p.lots for p,_ in rows[1:])+side*size==0
        assert 50*size >= (size*mark+9)//10+2
        assert all((cash_after[i]+rights[i])*20 > abs(p.lots)*mark
                   for i,(p,_) in enumerate(rows) if i and p.lots)
        r.update(gross=g,paid_in=collected,held=held,impairment=int(impairment),
                 other_cash_debits=payers,repriced_cash_debits=changed,
                 fractional_owners=sum(a.denominator!=1 for a in rights),
                 below_unit=sum((a*10**12).denominator!=1 for a in rights),
                 keys_before_fixed_accounts=2*reviewed,over_64=2*reviewed>64)
    return " ".join(map(str,wire)),expected,r


def run():
    cases = [book(total,i,m,s) for total in (1500,4992)
             for s in scenarios() for i,m in enumerate((8,12,16))]
    binary = Path(__file__).resolve().parents[2]/"target/controls/debug/gpr5-control"
    answer = subprocess.run([binary],text=True,check=True,capture_output=False,
        input="".join(w+"\n" for w,_,_ in cases),stdout=subprocess.PIPE).stdout.splitlines()
    assert len(answer)==len(cases)
    out=[]
    for actual,(_,expected,r) in zip(answer,cases):
        assert list(map(int,actual.split()))==expected,(expected,actual,r)
        out.append(r)
    return dict(books=out,matched=len(out),trader_entries=sum(r["traders"] for r in out),
                outcomes=dict(Counter(r["release"] for r in out)))


if __name__=="__main__":
    print(json.dumps(run(),sort_keys=True,indent=2))
