"""Independent P01 ledger. Cash is in atoms, economic values are in subatoms.

The position oracle stores an average entry, a common funding checkpoint and
two realized categories. It never imports the Rust transition implementation.
"""
from copy import deepcopy
from dataclasses import dataclass, field
from fractions import Fraction
from math import ceil, floor

SCALE = 10**6
BPS = 10_000


class Rejected(ValueError):
    """An action violates its financial preconditions."""


def require(condition, reason):
    if not condition:
        raise Rejected(reason)


@dataclass
class Leg:
    lots: int = 0
    entry: Fraction = Fraction()
    checkpoint: int = 0
    trading: int = 0
    funding: int = 0

    def open_pnl(self, price):
        return self.lots * (price - self.entry)

    def pending(self, index):
        return self.lots * (self.checkpoint - index)

    def claim(self, market):
        return self.trading + self.funding + self.open_pnl(market.price) + self.pending(market.index)

    def realize_funding(self, index):
        self.funding += self.pending(index)
        self.checkpoint = index if self.lots else 0

    def fill(self, delta, price, index):
        require(delta and price > 0, "empty fill or nonpositive price")
        self.realize_funding(index)
        old = self.lots
        remaining = old + delta
        basis = old * self.entry
        if old * delta >= 0:
            self.entry = Fraction(basis + delta * price, remaining)
        else:
            closed = min(abs(old), abs(delta)) * (1 if old > 0 else -1)
            # Discretize the gain on the closed slice; retain the full leftover
            # signed cost in the residual inventory. Fraction division is exact.
            realized = floor(closed * (price - self.entry))
            self.trading += realized
            # Match the cash flows at the exact rational execution price. The
            # closed entitlement is integral; the reopen retains its remainder.
            self.entry = Fraction(basis + delta * price + realized, remaining) if remaining else Fraction(0)
        self.lots = remaining
        self.checkpoint = index if remaining else 0

    def prepare(self, market):
        self.realize_funding(market.index)
        loss = self.open_pnl(market.price)
        if loss < 0:
            self.trading += int(loss)
            self.entry = Fraction(market.price)
        if self.trading * self.funding < 0:
            extinguish = min(abs(self.trading), abs(self.funding))
            direction = 1 if self.trading > 0 else -1
            self.trading -= direction * extinguish
            self.funding += direction * extinguish

    def apply_payment(self, amount):
        # Positive amount funds profit. A collection has the opposite sign.
        self.apply_subatoms(amount * SCALE)

    def apply_subatoms(self, remainder):
        for category in ("trading", "funding"):
            value = getattr(self, category)
            if value * remainder > 0:
                paid = min(abs(value), abs(remainder)) * (1 if remainder > 0 else -1)
                setattr(self, category, value - paid)
                remainder -= paid
        require(remainder == 0, "payment exceeds eligible categories")


@dataclass
class Account:
    cash: int = 0
    reserved: int = 0
    legs: dict = field(default_factory=dict)


@dataclass
class Market:
    price: int
    maker_stress_bps: int = 0
    index: int = 0
    im: int = 1000
    mm: int = 500
    pool: int = 0
    pool_fraction: int = 0
    dust: int = 0
    fees: int = 0
    restricted: bool = False


@dataclass(frozen=True)
class Journal:
    sequence: int
    market: int
    reason: str
    atoms: int

    def adjustment(self):
        # Only external recovery is supported at this phase. Each entry arises
        # from a measured external inflow; deposits and fees cannot issue X.
        require(self.reason == "external_recovery", "unknown journal reason")
        return self.atoms * SCALE


class Ledger:
    def __init__(self, markets):
        self.markets = {i: Market(price) for i, price in markets.items()}
        self.accounts = {}
        self.vault = self.surplus = self.sequence = 0
        self.journal = []
        self.transfers = []  # independent physical movement log
        self.audit()

    def totals(self):
        result = {}
        for mid, market in self.markets.items():
            legs = [a.legs[mid] for a in self.accounts.values() if mid in a.legs]
            signed = sum(l.claim(market) for l in legs)
            journal = sum(j.adjustment() for j in self.journal if j.market == mid)
            result[mid] = (sum(l.lots for l in legs), signed, market.pool * SCALE + market.pool_fraction, journal)
        return result

    def audit(self):
        require(all(0 <= a.reserved <= a.cash for a in self.accounts.values()), "invalid cash")
        require(all(m.pool >= 0 and m.fees >= 0 and m.price > 0 for m in self.markets.values()), "invalid market")
        allocations = sum(a.cash for a in self.accounts.values()) + sum(m.pool + m.fees for m in self.markets.values())
        fractions = sum(m.pool_fraction + m.dust for m in self.markets.values())
        require(all(0 <= m.pool_fraction < SCALE and m.dust >= 0 for m in self.markets.values()), "dust buckets")
        require((self.vault - allocations - self.surplus) * SCALE == fractions, "funded allocations")
        require(self.vault == sum(amount for _, _, _, amount in self.transfers), "custody movements")
        sources = [(s, m, a) for s, op, m, a in self.transfers if op == "recovery"]
        require(sources == [(j.sequence, j.market, j.atoms) for j in self.journal], "journal provenance")
        for exposure, claims, settlement, adjustment in self.totals().values():
            require(exposure == 0, "signed exposure")
            require(claims - settlement + adjustment == 0, "signed claims")
        require(self.vault <= 10**15, "custody bound")
        require(all(1 <= m.price <= 10**15 and abs(m.index) <= 10**15 for m in self.markets.values()), "snapshot bounds")
        for account in self.accounts.values():
            require(len(account.legs) <= 16 and account.cash <= 10**15, "account bounds")
            for leg in account.legs.values():
                require(abs(leg.lots) <= 10**8 and max(abs(leg.trading),abs(leg.funding)) <= 10**26, "position bounds")
                require(not leg.lots or 1 <= leg.entry <= 10**15, "entry bounds")
                require((leg.lots * leg.entry).denominator == 1, "fractional stored basis")

    def health(self, who):
        a = self.accounts[who]
        equity = a.cash * SCALE
        eligible = (a.cash - a.reserved) * SCALE
        mm = im = 0
        for mid, leg in a.legs.items():
            m = self.markets[mid]
            claim = leg.claim(m)
            equity += claim
            eligible += min(0, claim)
            notional = abs(leg.lots) * m.price
            mm += Fraction(notional * m.mm, BPS)
            im += Fraction(notional * m.im, BPS)
        return equity, equity - mm, eligible, im

    def withdrawable(self, who):
        a = self.accounts[who]
        # An actual withdrawal first requires collection of current losses.
        for mid, leg in a.legs.items():
            probe = deepcopy(leg)
            probe.prepare(self.markets[mid])
            if probe.trading + probe.funding < 0 or self.markets[mid].restricted:
                return 0
        _, _, eligible, im = self.health(who)
        return max(0, min(a.cash - a.reserved, floor(eligible / SCALE) - ceil(im / SCALE)))

    def apply(self, operation, *args):
        candidate = deepcopy(self)
        candidate.sequence += 1
        candidate._apply(operation, args)
        candidate.audit()
        self.__dict__.update(candidate.__dict__)

    def _apply(self, op, args):
        if op in ("deposit", "withdraw", "surplus", "recovery"):
            key, amount = args
            require(isinstance(amount, int) and amount > 0, "invalid transfer")
            signed_amount = -amount if op == "withdraw" else amount
            self.transfers.append((self.sequence, op, key, signed_amount))
            self.vault += signed_amount
            if op == "surplus":
                self.surplus += amount
            elif op == "recovery":
                self.markets[key].pool += amount
                self.journal.append(Journal(self.sequence, key, "external_recovery", amount))
            elif op == "withdraw":
                require(amount <= self.withdrawable(key), "withdrawal capacity")
                self.accounts[key].cash -= amount
            else:
                self.accounts.setdefault(key, Account()).cash += amount
            return
        if op == "mark":
            mid, price, index = args
            require(price > 0, "invalid mark")
            self.markets[mid].price, self.markets[mid].index = price, index
            return
        if op in ("fill", "route"):
            if op == "fill":
                left, right, mid, lots, price, fee_bps = args
                executions = [(right, lots, price)]
            else:
                left, mid, executions, fee_bps = args
            require(1 <= len(executions) <= 2 and fee_bps in (0, 2), "invalid route")
            require(len({left, *(name for name, _, _ in executions)}) == len(executions)+1, "duplicate participant")
            for _, quantity, price in executions:
                require(1 <= price <= 10**15 and 0 < abs(quantity) <= 2*10**8, "fill bounds")
                require(quantity * executions[0][1] > 0, "route direction")
            lots = sum(quantity for _, quantity, _ in executions)
            gross = sum(abs(quantity) * price for _, quantity, price in executions)
            require(abs(lots) <= 2*10**8, "route size")
            average = Fraction(gross, abs(lots))
            fee = ceil(Fraction(gross * fee_bps, BPS*SCALE))
            m = self.markets[mid]
            participants = [(left, lots, average)] + [(name, -quantity, price) for name, quantity, price in executions]
            for who, change, fill_price in participants:
                account = self.accounts[who]
                leg = account.legs.setdefault(mid, Leg())
                old_q = leg.lots
                pre_equity, pre_surplus, pre_eligible, _ = self.health(who)
                if who == left:
                    require(account.cash-account.reserved >= fee, "unfunded fee")
                    account.cash -= fee
                    m.fees += fee
                leg.fill(change, fill_price, m.index)
                require(abs(leg.lots) <= 10**8, "post position size")
                equity, surplus, eligible, im = self.health(who)
                reduces = old_q * leg.lots >= 0 and abs(leg.lots) < abs(old_q)
                extra = 0 if who == left or reduces else ceil(Fraction(
                    abs(leg.lots) * m.price * m.maker_stress_bps, BPS * SCALE))
                if eligible < (ceil(im / SCALE) + extra) * SCALE:
                    require(old_q * leg.lots >= 0 and abs(leg.lots) < abs(old_q)
                            and surplus >= pre_surplus and min(0, equity) >= min(0, pre_equity)
                            and min(0, eligible) >= min(0, pre_eligible), "post-fill admission")
            return
        if op == "checkpoint":
            who, mid = args
            self.accounts[who].legs[mid].realize_funding(self.markets[mid].index)
            return
        if op == "collect":
            (who,) = args
            a = self.accounts[who]
            for mid, leg in sorted(a.legs.items()):
                m = self.markets[mid]
                leg.prepare(m)
                debt = max(0, -leg.trading - leg.funding)
                atoms = min(a.cash - a.reserved, floor(debt / Fraction(SCALE)))
                leg.apply_payment(-atoms)
                a.cash -= atoms
                m.pool += atoms
                fraction = debt - atoms * SCALE
                if (0 < fraction < SCALE and a.cash > a.reserved
                        and all(other.lots == 0 for other in a.legs.values())):
                    leg.apply_subatoms(-fraction)
                    a.cash -= 1
                    whole, m.pool_fraction = divmod(m.pool_fraction + fraction, SCALE)
                    m.pool += whole
                    m.dust += SCALE - fraction
            return
        if op == "pay":
            who, mid, requested, minimum = args
            require(0 <= minimum <= requested, "invalid minimum")
            a, m = self.accounts[who], self.markets[mid]
            require(not m.restricted, "default gate")
            # Non-target legs are check-only. Caller must supply a collect action if needed.
            for other, leg in a.legs.items():
                checked = leg if other == mid else deepcopy(leg)
                checked.prepare(self.markets[other])
                require(checked.trading + checked.funding >= 0, "unresolved negative obligation")
            l = a.legs[mid]
            atoms = min(requested, (l.trading + l.funding) // SCALE, m.pool)
            require(atoms >= minimum, "insufficient eligible pool or claim")
            l.apply_payment(atoms)
            a.cash += atoms
            m.pool -= atoms
            return
        raise Rejected("unsupported action")
