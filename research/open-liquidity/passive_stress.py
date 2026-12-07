"""Independent single-lot marginal quotes and audited synthetic accounting paths."""
from copy import deepcopy
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Leg, Ledger, Rejected, SCALE

CAP = 8
DEPTH = 6

class Market:
    def __init__(self, cash=100):
        self.l = Ledger({0: 100 * SCALE})
        self.l.markets[0].maker_stress_bps = 200  # Fixed market parameter before any funding.
        self.l.apply("deposit", "owner", cash)
        self.l.apply("configure_exposure_budget", 0, CAP, 0)
        self.l.apply("commit_maker_lane","owner","owner","lp",0,cash,CAP,0)
        self.l.apply("create_isolated","t",0)
        self.l.apply("deposit","t",10000)
        self.anchor = 100
        self.used = [0, 0]
        self.ends = [DEPTH, DEPTH]
        self.slot = self.published = self.reprices = self.extensions = 0
        self.rows = []

    def quote(self, buy):
        b = int(buy)
        leg = self.l.accounts["lp"].legs.get(0, Leg())
        q, direction = leg.lots, -1 if buy else 1
        if (self.slot - self.published > 8 or abs(q + direction) > CAP or
                self.used[b] >= self.ends[b] or self.l.market_restricted(0)):
            return None
        potential = lambda n: abs(n) * (abs(n) - 1) // 2
        delta = potential(q + direction) - potential(q)
        p = self.anchor - direction * (1 + 2 * self.used[b] + delta)
        return p if 0 < p <= 1000000 else None

    def trial(self, buy, commit=False):
        price = self.quote(buy)
        if price is None:
            return "unavailable"
        book = self.l if commit else deepcopy(self.l)
        try:
            book.apply("fill","t","lp",0,1 if buy else -1,price*SCALE,2)
        except Rejected:
            return "inadmissible"
        if commit: self.used[int(buy)] += 1
        return "filled"

    def step(self, action, value=0):
        self.slot += 1
        m = self.l.markets[0]
        note = ""
        if action in ("buy","sell"):
            note = self.trial(action=="buy", True)
        elif action == "mark":
            self.l.apply("mark",0,value*SCALE,m.index)
        elif action == "fund":
            self.l.apply("mark",0,m.price,value*SCALE)
            for who in ("t","lp"): self.l.apply("checkpoint",who,0)
        elif action == "publish":
            self.anchor = m.price // SCALE
            self.published = self.slot
            self.reprices += 1
        elif action == "extend":
            self.ends = [self.used[i]+DEPTH for i in (0,1)]
            self.extensions += 1
        elif action == "delay": self.slot+=value
        elif action == "default": self.l.apply("record_default","lp",0)
        else: raise ValueError(action)
        self.l.audit()
        a = self.l.accounts["lp"]
        p = a.legs.get(0,Leg())
        m = self.l.markets[0]
        self.rows.append(dict(action=action, value=value, result=note, q=p.lots, cash=a.cash,
            realized=p.trading, unrealized=int(p.open_pnl(m.price)), funding=p.funding,
            pending=p.pending(m.index), equity=int(self.l.health("lp")[0]), exposureUsed=f"{abs(p.lots)}/{CAP}",
            nextBid=self.trial(False),nextAsk=self.trial(True),consumed=list(self.used),
            reprices=self.reprices, replenishments=self.extensions, restricted=self.l.market_restricted(0)))

def run():
    paths={
      "two_sided": (100,["buy","sell","publish"]*3),
      "one_sided_depth_replenishment": (400,["buy"]*6+["buy","extend","publish","buy","buy","buy"]),
      "rising_short_default": (40,["buy","buy",("mark",150),"default"]),
      "falling_long_default": (40,["sell","sell",("mark",50),"default"]),
      "oscillation_and_staleness": (150,["buy",("mark",118),"publish",("mark",82),("delay",9),"sell","publish","sell"]),
      "adverse_funding_and_reductions": (100,["sell","sell",("fund",3),"buy","buy"]),
      "thin_margin": (5,["buy","sell"])}
    result={}
    for name,(cash,actions) in paths.items():
        p=Market(cash)
        for act in actions:p.step(*act) if isinstance(act,tuple) else p.step(act)
        result[name]=p.rows
    assert result["rising_short_default"][-1]["restricted"] and result["falling_long_default"][-1]["restricted"]
    assert result["adverse_funding_and_reductions"][-1]["q"]==0
    assert result["adverse_funding_and_reductions"][-1]["funding"]==-6*SCALE
    assert result["thin_margin"][-1]["result"]=="inadmissible"
    assert result["oscillation_and_staleness"][5]["result"]=="unavailable"
    assert result["one_sided_depth_replenishment"][6]["result"]=="unavailable"
    return result

if __name__=="__main__":
    print(json.dumps(run(),indent=2))
