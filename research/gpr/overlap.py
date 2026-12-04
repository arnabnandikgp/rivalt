"""W-G11, exact independent accounting for two sealed flat cohorts sharing custody."""
from dataclasses import dataclass, field
from fractions import Fraction
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Leg, SCALE


@dataclass
class Award:
    face: Fraction
    budget: Fraction
    paid: Fraction = Fraction()


@dataclass
class Generation:
    rights: dict[str, Award]
    reserve: Fraction
    debt_written_off: Fraction


@dataclass
class Book:
    cash: dict[str, int]
    legs: dict[str, Leg] = field(default_factory=dict)
    history: list[Generation] = field(default_factory=list)
    fees: int = 0
    pool: Fraction = Fraction()
    mark: int = 100

    def __post_init__(self):
        self.custody = sum(self.cash.values())
        self.legs = {owner: Leg() for owner in self.cash}
        self.audit()

    def audit(self):
        assert sum(p.lots for p in self.legs.values()) == 0
        held = sum(g.reserve for g in self.history)
        assert sum(self.cash.values()) + self.fees + self.pool + held == self.custody
        live = sum(p.trading + p.funding + p.open_pnl(self.mark*SCALE) for p in self.legs.values()) / Fraction(SCALE)
        claims = resources = journal = Fraction()
        for g in self.history:
            owing = sum(a.budget-a.paid for a in g.rights.values())
            assert owing == g.reserve >= 0
            claims += owing
            resources += g.reserve
            journal += sum(a.face-a.budget for a in g.rights.values())-g.debt_written_off
        assert live + claims - self.pool - resources + journal == 0

    def trade(self, trader, maker, lots):
        self.legs[trader].fill(lots, self.mark*SCALE, 0)
        self.legs[maker].fill(-lots, self.mark*SCALE, 0)
        self.cash[trader] -= 1
        self.fees += 1
        self.audit()

    def collect(self, maker):
        debt = -Fraction(self.legs[maker].trading, SCALE)
        amount = min(self.cash[maker], debt)
        assert amount > 0
        self.cash[maker] -= amount
        self.legs[maker].trading += amount*SCALE
        self.pool += amount
        self.audit()

    def seal(self, debtor):
        assert all(p.lots == 0 for p in self.legs.values()) and self.cash[debtor] == 0
        faces = {key: Fraction(p.trading, SCALE) for key,p in self.legs.items() if p.trading > 0}
        loss = -Fraction(self.legs[debtor].trading, SCALE)
        assert loss > 0 and self.pool + loss == sum(faces.values())
        ratio = self.pool / sum(faces.values())
        rights = {key:Award(face,ratio*face) for key,face in faces.items()}
        self.history.append(Generation(rights,self.pool,loss))
        for p in self.legs.values():
            p.trading = 0
        self.pool = 0
        self.audit()

    def redeem(self, generation, owner):
        g = self.history[generation-1]
        right = g.rights[owner]
        assert right.paid == 0
        self.cash[owner] += right.budget
        g.reserve -= right.budget
        right.paid = right.budget
        self.audit()


def scenario(old_first):
    b = Book(dict(alice=150,bob=150,carol=150,first=80,second=150))
    for owner in ("alice","bob"):
        b.trade(owner,"first",1)
    b.mark = 150
    b.audit()
    for owner in ("alice","bob"):
        b.trade(owner,"first",-1)
    b.collect("first")
    b.seal("first")
    b.redeem(1,"alice")
    b.trade("carol","second",1)
    b.mark = 160
    b.audit()
    b.trade("carol","second",-1)
    b.collect("second")
    assert b.pool == 10
    b.pool -= 10
    b.legs["carol"].trading -= 10*SCALE
    b.cash["carol"] += 10
    b.audit()
    b.trade("carol","second",1)
    b.mark = 320
    b.audit()
    b.trade("carol","second",-1)
    b.collect("second")
    b.seal("second")
    assert [g.reserve for g in b.history] == [40,140]
    order = [(1,"bob"),(2,"carol")]
    for epoch,owner in order if old_first else reversed(order):
        b.redeem(epoch,owner)
    return {key:[int(a.face),int(a.paid)] for g in b.history for key,a in g.rights.items()}


if __name__ == "__main__":
    result = scenario(True)
    assert result == scenario(False) == {"alice":[50,40],"bob":[50,40],"carol":[160,140]}
    print(json.dumps(result, sort_keys=True))
