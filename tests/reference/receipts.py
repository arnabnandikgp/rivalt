"""Independent funded receipt arithmetic at a common market mark, using Python integers and Fractions."""
from copy import deepcopy
from dataclasses import dataclass, replace
from fractions import Fraction
from math import ceil
from ledger import BPS, SCALE, Leg, require

@dataclass(frozen=True)
class Member:
    identity: str
    q: int
    entry: Fraction
    checkpoint: int
    realized: int
    cash: int
    lane_fraction: int = 0

    def claim(self, price, funding):
        return self.realized + self.q * (price - self.entry + self.checkpoint - funding)

    def funded(self):
        return self.cash * SCALE + self.lane_fraction

    def key(self):
        return self.entry - self.checkpoint - Fraction(self.realized + self.funded(), self.q)

def explicit_closure(members, price, funding, maintenance_bps):
    """Close each row at face value and check its exact eligibility independently."""
    signed = {}
    for member in members:
        require(member.identity not in signed and member.q != 0, "duplicate or flat member")
        equity = member.funded() + member.claim(price, funding)
        require(equity.denominator == 1, "nonintegral cost basis")
        require(equity * BPS <= abs(member.q) * price * maintenance_bps, "healthy member")
        signed[member.identity] = int(equity)
    return signed

def interval_reserves(members, lower, upper, price, funding):
    """Bound every member separately using interval endpoints, independently of Rust's Q/W formula."""
    positive = negative = 0
    exact = sum(m.funded() + m.claim(price, funding) for m in members)
    for member in members:
        require(lower <= member.key() < upper, "foreign key interval")
        outcomes = [member.q * (price-funding-endpoint) for endpoint in (lower,upper)]
        positive += max(0,*outcomes)
        negative += max(0,*(-value for value in outcomes))
    if positive == 0:
        return 0, -int(exact), True
    if negative == 0:
        return int(exact), 0, True
    return min(positive, int(exact)+negative), negative, False


class ReceiptMarket:
    """One market and custody shard with explicit historical positions and SPL-like whole-atom moves.

    Members occupy the selected risk shard. Their matched peers and the funded receiver occupy other shards.
    Every input position begins opposite its own peer at the same entry and checkpoint.
    The receiver can hold a pre-existing position and realized balance. A commit leaves individual
    rows unchanged. Generation references determine which rows still contribute active claims.
    """
    def __init__(self, members, receiver, price, funding, pool, insurance, capacity, *, im=1000, mm=500, epoch_cap=None):
        self.rows = {m.identity: m for m in members}
        require(len(self.rows) == len(members) and receiver.identity not in self.rows, "duplicate member")
        self.peers = [replace(m, q=-m.q, realized=-m.realized, cash=0, lane_fraction=0)
                      for m in [*members, receiver]]
        self.receiver = receiver
        self.capacity, self.im, self.mm = capacity, im, mm
        self.epoch_cap = insurance if epoch_cap is None else epoch_cap
        self.price, self.funding = price, funding
        self.available, self.insurance = pool*SCALE, insurance
        self.fee_units=0
        self.restricted=False
        self.source_remainder = self.drawn_atoms = 0
        self.initial_insurance = insurance
        funded = sum(m.funded() for m in [*members, receiver]) + self.available
        require(funded % SCALE == 0, "opening SPL funding must be integral")
        self.vault = funded // SCALE
        self.generation = 1
        self.stale, self.receipts, self.released = {}, {}, {}
        self.journal = [("opening recovery", pool*SCALE)] if pool else []
        self.audit()

    def totals(self):
        live = [m for k,m in self.rows.items() if k not in self.stale] + [self.receiver, *self.peers]
        exposure = sum(m.q for m in live)
        claims = sum(m.claim(self.price,self.funding) for m in live)
        resources = self.available + self.source_remainder
        for r in self.receipts.values():
            claims += sum(r["unsettled"].values())
            resources += r["claim_reserve"] + r["refund_reserve"]
        return exposure, claims, resources, sum(amount for _,amount in self.journal)

    def audit(self):
        exposure, claims, resources, journal = self.totals()
        require(exposure == 0 and claims+journal == resources, "signed exposure or claims mismatch")
        active = self.receiver.funded() + sum(m.funded() for k,m in self.rows.items() if k not in self.stale)
        active += sum(peer.funded() for peer in self.peers)
        # Funded positive residues are owned and disjoint from available market resources.
        require(self.vault*SCALE == active + sum(self.released.values())+resources+self.fee_units, "funded custody mismatch")
        require(self.insurance == self.initial_insurance-sum(
            v for kind,v in self.journal if kind in ("draw","refund"))//SCALE, "insurance token mismatch")
        require(0 <= self.source_remainder < SCALE and self.available >= 0, "overdrawn resources")

    def apply(self, name, *args):
        require(name in ("commit","materialize","finalize","mark","open_pair","restrict"), "unknown receipt transition")
        candidate = deepcopy(self)
        getattr(candidate,"_"+name)(*args)
        candidate.audit()
        self.__dict__.update(candidate.__dict__)

    def _mark(self, price, funding):
        require(price > 0, "invalid mark")
        self.price, self.funding = price,funding

    def _restrict(self):
        self.restricted=True

    def _open_pair(self, key, q, cash, peer_cash):
        require(not self.restricted and q and key not in self.stale,"stale position or restricted market")
        require(key not in self.rows or not self.rows[key].q,"position already open")
        fee=ceil(Fraction(abs(q)*self.price*2,10_000*SCALE))
        required=ceil(Fraction(abs(q)*self.price*self.im,10_000*SCALE))
        require(cash-fee>=required and peer_cash>=required,"not funded at initial margin")
        self.vault+=cash+peer_cash
        self.fee_units+=fee*SCALE
        self.rows[key]=Member(key,q,self.price,self.funding,0,cash-fee)
        self.peers.append(Member("peer:"+key,-q,self.price,self.funding,0,peer_cash))

    def _commit(self, expected, lower, upper):
        require(not self.restricted, "default disables new collective closure")
        require(expected == self.generation and lower < upper, "stale generation or interval")
        members = [m for key,m in self.rows.items() if key not in self.stale and m.q and lower<=m.key()<upper]
        require(members and all(m.q*members[0].q>0 for m in members), "empty or mixed-side cohort")
        x = Fraction(self.price*(BPS-(self.mm if members[0].q>0 else -self.mm)),BPS)-self.funding
        require(x<=lower if members[0].q>0 else x>=upper,"not a full breach")
        frozen = explicit_closure(members,self.price,self.funding,self.mm)
        gross = sum(m.q for m in members)
        r = self.receiver
        post = Leg(r.q,r.entry,r.checkpoint,r.realized,0)
        post.fill(gross, self.price, self.funding)
        received = replace(r,q=post.lots,entry=post.entry,checkpoint=post.checkpoint,realized=post.trading+post.funding)
        require(received.claim(self.price,self.funding)==r.claim(self.price,self.funding),"receiver transfer changed claim")
        eligible = received.funded()+min(0,received.claim(self.price,self.funding))
        initial = ceil(Fraction(abs(received.q)*self.price*self.im,BPS*SCALE))
        require(abs(received.q)<=self.capacity and eligible>=initial*SCALE,"receiver cap or admission")
        bound, deficit, exact = interval_reserves(members, lower, upper, self.price, self.funding)
        draw = ceil(Fraction(deficit,SCALE))
        require(draw<=min(self.insurance,self.epoch_cap-self.drawn_atoms),"unfunded gross insurance draw")
        refund = draw*SCALE-(deficit if exact else 0)
        cash = sum(m.funded() for m in members)
        require(self.available+cash+draw*SCALE>=bound+refund,"insufficient disjoint reserves")
        self.available += cash+draw*SCALE-bound-refund
        self.insurance -= draw
        self.vault += draw
        self.drawn_atoms += draw
        if draw:
            self.journal.append(("draw",draw*SCALE))
        self.receiver = received
        self.receipts[expected] = dict(unsettled=frozen, draw=draw,claim_reserve=bound,refund_reserve=refund,
                                       cancelled=0,closed=False, price=self.price,index=self.funding)
        self.stale.update({m.identity:expected for m in members})
        self.generation += 1

    def _materialize(self, generation, who):
        require(self.stale.get(who)==generation and generation in self.receipts,"wrong member or generation")
        r = self.receipts[generation]
        old = self.rows[who]
        amount = int(old.funded()+old.claim(r["price"],r["index"]))
        require(r["unsettled"].pop(who)==amount, "historical entitlement changed")
        if amount>0:
            require(r["claim_reserve"]>=amount,"claim underfunded")
            r["claim_reserve"]-=amount
            self.released[who]=self.released.get(who,0)+amount
        elif amount<0:
            r["cancelled"]-=amount
            self.journal.append(("member debt write-off",amount))
        del self.stale[who]
        self.rows[who] = replace(old,q=0,entry=0,checkpoint=0,realized=0,cash=0,lane_fraction=0)

    def _finalize(self,generation):
        require(generation in self.receipts,"unknown closure")
        r=self.receipts[generation]
        require(not r["unsettled"] and not r["closed"],"unmaterialized or spent receipt")
        excess = r["draw"]*SCALE-r["cancelled"]
        require(0<=excess<=r["refund_reserve"],"insufficient source refund reserve")
        self.available += r["claim_reserve"]+r["refund_reserve"]-excess
        atoms,self.source_remainder=divmod(self.source_remainder+excess,SCALE)
        self.vault-=atoms
        self.insurance+=atoms
        if atoms:
            self.journal.append(("refund",-atoms*SCALE))
        r.update(closed=True,claim_reserve=0,refund_reserve=0)
