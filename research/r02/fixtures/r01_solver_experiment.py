"""Rivalt R01 host research. Exact health-domain solver (ordinary immediate orders).
Run beside maker_curve_reference.py and sweep.jsonl. No Rust/SVM claims.
"""
from dataclasses import dataclass
from itertools import combinations
from functools import lru_cache
from math import gcd,lcm
from pathlib import Path
import json, random, collections
from maker_curve_reference import Curve, Region, quote, capacity
U=10**12; PQUANT=10**6; BPS=10000
ceil=lambda n,d:-(-n//d)
@dataclass(frozen=True)
class Pos:
    q:int; b:int; j:int; t:int; f:int
@dataclass(frozen=True)
class Row:
    p:Pos; mark:int; index:int; im:int; mm:int
@dataclass(frozen=True)
class Person:
    cash:int; fraction:int; reserve:int; extra:int; cap:int; rows:tuple
@dataclass(frozen=True)
class Maker:
    person:Person; curve:Curve; anchor:int; consumed:int=0

def claim(r):
    p=r.p; return p.q*r.mark-p.b+p.t+p.f+p.j-p.q*r.index

def transition(r,d,g):
    # Independent translation of Position::fill_notional; rounded basis/trading.
    p=r.p; signed=(1 if d>0 else -1)*g*U; f=p.f+p.j-p.q*r.index; q=p.q+d
    realized=0
    if p.q and p.q*d<0:
        z=min(abs(p.q),abs(d))
        realized=((-signed*z)//(abs(d)*PQUANT))*PQUANT-ceil(p.b*z,abs(p.q)*PQUANT)*PQUANT
    return Row(Pos(q,p.b+signed+realized,q*r.index,p.t+realized,f),r.mark,r.index,r.im,r.mm)

def health(p,rows=None,cash=None):
    rows=p.rows if rows is None else rows; cash=p.cash if cash is None else cash
    c=cash*U+p.fraction; n=[claim(r) for r in rows]
    e=c+sum(n); a=c-p.reserve*U+sum(min(v,0) for v in n)
    h=BPS*e-sum(abs(r.p.q)*r.mark*r.mm for r in rows)
    m=ceil(sum(abs(r.p.q)*r.mark*r.im for r in rows),BPS*U)
    return e,a,h,m

def ref_admit(p,d,g,f,stress):
    r=p.rows[0]; post=transition(r,d,g); q=post.p.q
    assert claim(post)==claim(r)+d*r.mark-(1 if d>0 else -1)*g*U
    if abs(q)>p.cap or p.cash-f<p.reserve: return False
    e,a,h,m=health(p,(post,)+p.rows[1:],p.cash-f); e0,a0,h0,_=health(p)
    red=r.p.q*q>=0 and abs(q)<abs(r.p.q)
    s=0 if red else ceil(abs(q)*r.mark*stress,BPS*U)
    return a>=U*(m+s+p.extra) or (red and h>=h0 and e>=min(e0,0) and a>=min(a0,0))

def fast_admit(p,d,g,f,stress):
    r=p.rows[0]; q=r.p.q+d
    if abs(q)>p.cap or p.cash-f<p.reserve:return False
    c=(p.cash-f)*U+p.fraction; n=claim(r)+d*r.mark-(1 if d>0 else -1)*g*U
    other=p.rows[1:]; e=c+n+sum(claim(v) for v in other); a=c-p.reserve*U+min(n,0)+sum(min(claim(v),0) for v in other)
    h=BPS*e-abs(q)*r.mark*r.mm-sum(abs(v.p.q)*v.mark*v.mm for v in other)
    m=ceil(abs(q)*r.mark*r.im+sum(abs(v.p.q)*v.mark*v.im for v in other),BPS*U)
    red=r.p.q*q>=0 and abs(q)<abs(r.p.q)
    st=0 if red else ceil(abs(q)*r.mark*stress,BPS*U)
    e0,a0,h0,_=health(p)
    return a>=U*(m+st+p.extra) or (red and h>=h0 and e>=min(e0,0) and a>=min(a0,0))

def intersect(a,b):
    return merge([(max(l,x),min(r,y)) for l,r in a for x,y in b if max(l,x)<=min(r,y)])
def merge(a):
    out=[]
    for l,r in sorted(a):
        if out and l<=out[-1][1]+1: out[-1]=(out[-1][0],max(r,out[-1][1]))
        else: out.append((l,r))
    return out

def complement(a,l,r):
    out=[]
    for x,y in a:
        if l<x:out.append((l,x-1))
        l=y+1
    if l<=r:out.append((l,r))
    return out

def first(l,r,p):
    # first true, sentinel r+1
    while l<=r:
        m=(l+r)//2
        if p(m):r=m-1
        else:l=m+1
    return l

def argmin(l,r,f):
    return first(l,r-1,lambda x:f(x+1)>f(x)) # rightmost minimum

def superlevel(l,r,f):
    # exact for discrete convex f, incl affine
    if l>r:return []
    if max(f(l),f(r))<0:return []
    m=argmin(l,r,f)
    if f(m)>=0:return [(l,r)]
    out=[]
    if f(l)>=0:out.append((l,first(l,m,lambda x:f(x)<0)-1))
    if f(r)>=0:out.append((first(m,r,lambda x:f(x)>=0),r))
    return out

def monotone(l,r,f,increasing):
    if increasing:
        x=first(l,r,lambda x:f(x)>=0)
        return [(x,r)] if x<=r else []
    x=first(l,r,lambda x:f(x)<0)-1
    return [(l,x)] if x>=l else []

def trader_domain(p,d,maxfee,limit,buy):
    r=p.rows[0]; q=r.p.q+d; size=abs(d)
    if abs(q)>p.cap:return []
    c=p.cash*U+p.fraction; a=c-p.reserve*U+sum(min(claim(v),0) for v in p.rows[1:]); e=c+sum(claim(v) for v in p.rows[1:]); n=claim(r)+d*r.mark
    m=ceil(abs(q)*r.mark*r.im+sum(abs(v.p.q)*v.mark*v.im for v in p.rows[1:]),BPS*U)*U+p.extra*U
    mm=abs(q)*r.mark*r.mm+sum(abs(v.p.q)*v.mark*v.mm for v in p.rows[1:]); e0,a0,h0,_=health(p)
    f=lambda g:ceil(g,5000); base=lambda g:a-f(g)*U; N=lambda g:n+(-1 if buy else 1)*g*U; E=lambda g:e-f(g)*U+N(g)
    l,h=size,size*1_000_000
    def solve(tests):
        a0=[(l,h)]
        for fn,inc in tests:a0=intersect(a0,monotone(l,h,fn,inc))
        return a0
    common=[(lambda g:p.cash-p.reserve-f(g),False),(lambda g:maxfee-f(g),False),(lambda g:limit-g-f(g) if buy else g-f(g)-limit,not buy)]
    ans=solve(common+[(lambda g:base(g)-m,False),(lambda g:base(g)+N(g)-m,not buy)])
    if r.p.q*q>=0 and abs(q)<abs(r.p.q):
        ans=merge(ans+solve(common+[(lambda g:BPS*E(g)-mm-h0,not buy),(lambda g:E(g)-min(e0,0),not buy),(lambda g:base(g)-min(a0,0),False),(lambda g:base(g)+N(g)-min(a0,0),not buy)]))
    return ans

def maker_hard(m,side,Q):
    p=m.person; q=p.rows[0].p.q; d=-1 if side==0 else 1
    hi=min(Q,capacity(m.curve,side,q,m.consumed),p.cap-d*q); lo=max(1,-p.cap-d*q)
    if p.cash<p.reserve or hi<lo:return 1,0
    def valid(z):
        try:quote(m.curve,m.anchor,side,z,q,m.consumed);return True
        except ValueError:return False
    if not valid(1):return 1,0
    hi=first(1,hi,lambda z:not valid(z))-1
    return lo,hi

def fee(g):return ceil(g,5000)
def route_key(lots,g,buy):
    net=g+fee(g) if buy else g-fee(g)
    return ((-net if buy else net),-sum(z>0 for z in lots),tuple(z>0 for z in lots),tuple(lots))

def optimize(trader,makers,buy,Q,limit,maxfee,stress,exhaustive=False,hybrid=False):
    side=0 if buy else 1; d=-1 if buy else 1; n=len(makers); hard=[maker_hard(m,side,Q) for m in makers]
    counts=collections.Counter(); best=None; bestkey=None
    @lru_cache(None)
    def gross(i,z):
        counts['gross']+=1
        m=makers[i]; return quote(m.curve,m.anchor,side,z,m.person.rows[0].p.q,m.consumed) if z else 0
    def consider(lots):
        nonlocal best,bestkey
        g=sum(gross(i,z) for i,z in enumerate(lots) if z)
        if fee(g)>maxfee or (g+fee(g)>limit if buy else g-fee(g)<limit):return
        counts['full_checks']+=1
        def check(p,dd,gg,ff,ss):
            counts['participant_checks']+=1
            b=ref_admit(p,dd,gg,ff,ss)
            assert fast_admit(p,dd,gg,ff,ss)==b
            return b
        if not check(trader,-d*Q,g,fee(g),0):return False
        if not all(check(makers[i].person,d*z,gross(i,z),0,stress) for i,z in enumerate(lots) if z):return False
        key=route_key(lots,g,buy)
        if bestkey is None or key>bestkey:bestkey=key;best=(tuple(lots),g)
        return True
    for i,(lo,hi) in enumerate(hard):
        if lo<=Q<=hi:consider([Q if j==i else 0 for j in range(n)])
    if exhaustive:
        for i,j in combinations(range(n),2):
            lo=max(hard[i][0],Q-hard[j][1]);hi=min(hard[i][1],Q-hard[j][0])
            for k in range(lo,hi+1):consider([k if x==i else Q-k if x==j else 0 for x in range(n)])
        return best,counts
    r=trader.rows[0]; td=trader_domain(trader,-d*Q,maxfee,limit,buy)
    if not td:return best,counts
    den=BPS*U; period=lcm(den//gcd(r.mark*r.im,den),den//gcd(r.mark*stress,den))
    # current isolated maker lanes share market snapshot. No restricted/default or chunk semantics.
    def maker_intervals(i,z,l,h):
        p=makers[i].person; r=p.rows[0]; q=r.p.q; c=p.cash*U+p.fraction; a=c-p.reserve*U; e0,a0,h0,_=health(p)
        assert len(p.rows)==1
        # split at reduction/zero boundary (z is ascending or descending in t)
        chunks=[(l,h)]
        if q*d<0:
            if z(l)<z(h): cut=first(l,h,lambda t:z(t)>abs(q))
            else:cut=first(l,h,lambda t:z(t)<=abs(q))
            chunks=[(x,y) for x,y in [(l,cut-1),(cut,h)] if x<=y]
        out=[]
        for x,y in chunks:
            red=q*(q+d*z(x))>=0 and abs(q+d*z(x))<abs(q)
            @lru_cache(None)
            def N(t):return claim(r)+d*(z(t)*r.mark-gross(i,z(t))*U)
            @lru_cache(None)
            def req(t):
                lots=abs(q+d*z(t));return U*(ceil(lots*r.mark*r.im,den)+(0 if red else ceil(lots*r.mark*stress,den))+p.extra)
            def test(fs):
                a0=[(x,y)]
                for fn in fs:
                    a0=[v for lo,hi in a0 for v in superlevel(lo,hi,fn)]
                return a0
            out+=test([lambda t:a-req(t),lambda t:a+N(t)-req(t)])
            if red and a>=min(a0,0):
                out+=test([lambda t:BPS*(c+N(t))-abs(q+d*z(t))*r.mark*r.mm-h0,lambda t:c+N(t)-min(e0,0),lambda t:a+N(t)-min(a0,0)])
        return merge(out)
    for i,j in combinations(range(n),2):
        lo=max(hard[i][0],Q-hard[j][1]);hi=min(hard[i][1],Q-hard[j][0])
        if lo>hi:continue
        if hybrid:
            # Best price over hard bounds and exact trader-gross domain. If makers
            # admit that witness, it is a certificate of pair-optimality.
            sign=1 if buy else -1
            G=lambda k:gross(i,k)+gross(j,Q-k)
            H=lambda k:sign*G(k)
            opts=[]
            for gl,gh in td:
                hl,hh=(gl,gh) if buy else (-gh,-gl)
                intervals=intersect(superlevel(lo,hi,lambda k:H(k)-hl),complement(superlevel(lo,hi,lambda k:H(k)-hh-1),lo,hi))
                for x,y in intervals:
                    t=argmin(x,y,H)
                    if not buy and t<y:
                        net=G(t)-fee(G(t));t=first(t+1,y,lambda v:G(v)-fee(G(v))<net)-1
                    lots=[t if a==i else Q-t if a==j else 0 for a in range(n)]
                    opts.append((route_key(lots,G(t),buy),lots))
            if not opts:
                counts['fast_empty_pairs']+=1;continue
            _,lots=max(opts)
            if consider(lots):
                counts['fast_optimal_pairs']+=1;continue
            counts['fallback_pairs']+=1
        # for each present residue, k=base+period*t
        for base in range(lo,min(hi,lo+period-1)+1):
            counts['residues']+=1; end=(hi-base)//period; z=lambda t:base+period*t; w=lambda t:Q-z(t)
            D=intersect(maker_intervals(i,z,0,end),maker_intervals(j,w,0,end))
            if not D:continue
            @lru_cache(None)
            def G(t):return gross(i,z(t))+gross(j,w(t))
            sign=1 if buy else -1
            H=lambda t:sign*G(t) # discrete convex
            for l,h in D:
                for gl,gh in td:
                    hl,hh=(gl,gh) if buy else (-gh,-gl)
                    valid=intersect(superlevel(l,h,lambda t:H(t)-hl),complement(superlevel(l,h,lambda t:H(t)-hh-1),l,h))
                    for x,y in valid:
                        t=argmin(x,y,H)
                        if not buy:
                            net=G(t)-fee(G(t)); t=first(t+1,y,lambda v:G(v)-fee(G(v))<net)-1 if t<y else t
                        lots=[z(t) if a==i else w(t) if a==j else 0 for a in range(n)]
                        # Verify proposed health-domain witness against full reference transition.
                        g=G(t); assert ref_admit(trader,-d*Q,g,fee(g),0) and all(ref_admit(makers[a].person,d*v,gross(a,v),0,stress) for a,v in enumerate(lots) if v)
                        consider(lots)
    return best,counts

def flat_fixture(hybrid=False):
    rows=[json.loads(l) for l in Path(__file__).with_name('sweep.jsonl').read_text().splitlines()]; c=collections.Counter()
    for row in rows:
        r=Row(Pos(0,0,0,0,0),1000*U,0,1000,500); p=Person(100000,0,0,0,16,(r,)); makers=[]
        for b in row['books']:
            reg=(Region(16,0,b['slope']),);makers.append(Maker(Person(100000,0,0,0,b['base_cap'],(r,)),Curve(reg,reg,tick=0),b['anchor']))
        got,work=optimize(p,makers,row['buy'],row['quantity'],30000 if row['buy'] else 1,8,200,hybrid=hybrid)
        witness=row['witness']; assert bool(got)==bool(witness)
        if got:
            net=got[1]+(1 if row['buy'] else -1)*fee(got[1]);assert net==witness['all_in'];c['feasible']+=1
        else:c['infeasible']+=1
        c.update(work)
    return dict(c)

def random_fixture(N=2400,hybrid=False,broader=False):
    rng=random.Random(20261205); c=collections.Counter(); maxwork=0; cases=collections.Counter()
    for it in range(N):
        buy=rng.choice([True,False]);Q=rng.randint(1,32);stress=rng.choice([0,200,500]);im=rng.choice([500,1000,2000]);mm=im//2; mark=rng.choice([5,6,10,20,40,100,150])*U+rng.choice([0,0,U//4]); index=rng.randint(-4,4)*U//8
        if broader and it%3==0:mark+=PQUANT
        def person(maker):
            def row(P,I,im,mm):
                q=rng.randint(-15,15); entry=rng.randint(1,150)*U+rng.randint(0,3)*U//4
                return Row(Pos(q,q*entry,q*(I+rng.randint(-3,3)*U//8),rng.randint(-100,100)*U+rng.randint(0,7)*U//8,rng.randint(-30,30)*U),P,I,im,mm)
            r=row(mark,index,im,mm); rows=(r,)
            if not maker and it%3==0:rows+=(row(50*U,0,1000,500),row(20*U,0,2000,1000))
            cash=rng.randint(0,450)+(10000 if broader and it%2==0 else 0);return Person(cash,rng.randint(0,7)*U//8 if maker else 0,rng.randint(0,min(20,cash)),0,rng.randint(5,40),rows)
        p=person(False); makers=[]
        for j in range(rng.choice([2,3])):
            depth=rng.randint(6,40); split=rng.randint(1,depth-1); slope=rng.randint(0,3); off=rng.randint(0,4); regs=(Region(split,off,slope),Region(depth,off+slope*(split-1)+rng.randint(0,3),rng.randint(0,3)))
            curve=Curve(regs,regs,target=rng.randint(-5,5),step=rng.randint(1,8),tick=rng.randint(0,3),long_cap=40,short_cap=40,reduce_only=it%17==0)
            makers.append(Maker(person(True),curve,rng.randint(10,150),rng.randint(0,5)))
        limit=rng.randint(20,5000) if buy else rng.randint(0,1000); maxfee=rng.randint(0,5)
        ref,rw=optimize(p,makers,buy,Q,limit,maxfee,stress,True); got,w=optimize(p,makers,buy,Q,limit,maxfee,stress,hybrid=hybrid)
        assert ref==got,(it,ref,got,p,makers)
        cases['feasible' if got else 'infeasible']+=1; cases['cross' if len(p.rows)>1 else 'isolated']+=1
        c.update(w);c['reference_full_checks']+=rw['full_checks'];maxwork=max(maxwork,w['residues'])
    return dict(cases|{})|dict(c)|{'max_residues':maxwork,'seed':20261205}

def rounding_fixture():
    # Flat maker example: valid core state, signed lifecycle reachability unqualified.
    R=Row(Pos(0,0,0,-(100000*U-U//10),0),25*U//4,0,1000,500)
    p=Person(100000,0,0,0,60000,(R,));reg=(Region(100000,0,0),); m=Maker(p,Curve(reg,reg,tick=0),7)
    tr=Person(1000000,0,0,0,100000,(Row(Pos(0,0,0,0,0),R.mark,0,1000,500),))
    assert [z for z in range(1,101) if ref_admit(p,-z,7*z,0,200)]==list(range(8,101,8))
    out={}
    for Q in (99999,100000):
        res,w=optimize(tr,[m,m],True,Q,1000000,1000,200);out[Q]={'route':res,'work':dict(w)}
    return out

if __name__=='__main__':
    print(json.dumps({'flat':flat_fixture(),'flat_hybrid':flat_fixture(True),'random':random_fixture(),'random_hybrid':random_fixture(hybrid=True),'broader_hybrid':random_fixture(1200,hybrid=True,broader=True),'rounding':rounding_fixture()},indent=2))
