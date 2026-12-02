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
        self.net_realized()

    def net_realized(self):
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
    isolated_market: int | None = None
    payment_delegate: tuple[str, int] | None = None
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
    lifetime_fees: int = 0
    swept_fees: int = 0
    insurance_funded: int = 0
    insurance_vault: int = 0
    insurance_surplus: int = 0
    restricted: bool = False
    default_epoch: int = 0
    policy_revision: int = 1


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
        self.time = 0
        self.default_evidence = []
        self.insurance_movements = []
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
        sweeps = [(s, mid, -a) for s, op, mid, a in self.transfers if op == "sweep"]
        require(sweeps == [(s, mid, a) for s, op, mid, a in self.insurance_movements if op == "sweep"],
                "fee sweep transfer pairing")
        for mid, m in self.markets.items():
            receipts = [(op, a) for _, op, i, a in self.insurance_movements if i == mid]
            require(m.insurance_vault == sum(a for _, a in receipts) == m.insurance_funded + m.insurance_surplus,
                    "insurance physical custody")
            require(m.insurance_funded == sum(a for op, a in receipts if op != "insurance_surplus"),
                    "insurance reserve provenance")
            require(m.swept_fees == sum(a for op, a in receipts if op == "sweep")
                    and 0 <= m.swept_fees <= m.lifetime_fees // 4
                    and m.fees + m.swept_fees == m.lifetime_fees, "originating market fee allocation")
        sources = [(s, m, a) for s, op, m, a in self.transfers if op == "recovery"]
        require(sources == [(j.sequence, j.market, j.atoms) for j in self.journal], "journal provenance")
        cases = {mid: (epoch, rev) for _, mid, epoch, rev, _, _ in self.default_evidence}
        require(len(cases) == len(self.default_evidence), "duplicate unresolved default")
        for seq, mid, epoch, rev, who, deficit in self.default_evidence:
            require(0 < seq <= self.sequence and deficit > 0 and self.accounts[who].isolated_market == mid,
                    "unverified default evidence")
        for mid, market in self.markets.items():
            require((market.restricted, market.default_epoch, market.policy_revision) ==
                    (mid in cases, *cases.get(mid, (0, 1))), "default policy provenance")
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

    def monitored_health(self, who):
        equity, surplus, _, _ = self.health(who)
        withheld = sum(max(0, leg.claim(self.markets[mid])) for mid, leg in self.accounts[who].legs.items()
                       if self.markets[mid].restricted)
        return equity - withheld, surplus - withheld

    def depends_on_restriction(self, who):
        return any(self.markets[mid].restricted and (leg.lots or leg.trading or leg.funding)
                   for mid, leg in self.accounts[who].legs.items())

    def withdrawable(self, who):
        preview = deepcopy(self)
        try:
            preview._collect(who, recognize_open=False)
            return preview._remaining_capacity(who)
        except Rejected:
            return 0

    def _remaining_capacity(self, who):
        a = self.accounts[who]
        for mid, leg in a.legs.items():
            require(leg.trading + leg.funding >= 0, "unresolved obligation")
        _, _, eligible, im = self.health(who)
        return max(0, min(a.cash - a.reserved, floor(eligible / SCALE) - ceil(im / SCALE)))

    def _collect(self, who, recognize_open):
        account = self.accounts[who]
        all_flat = all(not leg.lots for leg in account.legs.values())
        for mid, leg in sorted(account.legs.items()):
            market = self.markets[mid]
            if recognize_open:
                leg.prepare(market)
            else:
                leg.realize_funding(market.index)
                leg.net_realized()
            debt = max(0, -leg.trading - leg.funding)
            amount = min(account.cash - account.reserved, floor(Fraction(debt, SCALE)))
            leg.apply_payment(-amount)
            account.cash -= amount
            market.pool += amount
            fraction = debt - amount * SCALE
            if (all_flat or not recognize_open) and account.cash > account.reserved and 0 < fraction < SCALE:
                leg.apply_subatoms(-fraction)
                account.cash -= 1
                whole, market.pool_fraction = divmod(market.pool_fraction + fraction, SCALE)
                market.pool += whole
                market.dust += SCALE - fraction

    def apply(self, operation, *args):
        self.apply_atomic([(operation, *args)])

    def apply_atomic(self, actions):
        candidate = deepcopy(self)
        for operation, *args in actions:
            candidate.sequence += 1
            candidate._apply(operation, args)
            candidate.audit()
        self.__dict__.update(candidate.__dict__)

    def _apply(self, op, args):
        if op == "advance_clock":
            (new_time,) = args
            require(new_time >= self.time, "clock rewind")
            self.time = new_time
            return
        if op == "set_payment_delegate":
            signer, who, delegate, expiry = args
            require(signer == who and (delegate and expiry > self.time or delegate is None and expiry == 0),
                    "owner and current delegation required")
            self.accounts[who].payment_delegate = (delegate, expiry) if delegate is not None else None
            return
        if op == "create_isolated":
            who, mid = args
            require(who not in self.accounts and mid in self.markets, "fresh isolated identity")
            self.accounts[who] = Account(isolated_market=mid)
            return
        if op == "record_default":
            who, mid = args
            a = self.accounts[who]
            m = self.markets[mid]
            require(a.isolated_market == mid and mid in a.legs, "isolated evidence required")
            require(not m.restricted, "already restricted")
            equity = a.cash * SCALE + a.legs[mid].claim(m)
            require(equity < 0, "nonnegative isolated equity")
            m.default_epoch += 1
            m.policy_revision += 1
            m.restricted = True
            self.default_evidence.append((self.sequence, mid, m.default_epoch, m.policy_revision, who, -equity))
            return
        if op in ("insurance_top_up", "insurance_surplus", "sweep"):
            mid = args[0]
            m = self.markets[mid]
            if op == "sweep":
                # Derive cumulative entitlement from gross historic fees independently of the program's carry.
                amount = m.lifetime_fees // 4 - m.swept_fees
                require(amount > 0, "no accrued insurance fees")
                self.vault -= amount
                self.transfers.append((self.sequence, op, mid, -amount))
                m.fees -= amount
                m.swept_fees += amount
            else:
                amount = args[1]
                require(isinstance(amount, int) and amount > 0, "invalid insurance deposit")
            m.insurance_vault += amount
            require(m.insurance_vault <= 10**15, "insurance vault bound")
            self.insurance_movements.append((self.sequence, op, mid, amount))
            if op == "insurance_surplus":
                m.insurance_surplus += amount
            else:
                m.insurance_funded += amount
            return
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
                self._collect(key, recognize_open=False)
                require(amount <= self._remaining_capacity(key), "withdrawal capacity")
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
                require(account.isolated_market in (None, mid), "foreign isolated market")
                restricted = m.restricted or self.depends_on_restriction(who)
                pre_risk = self.monitored_health(who)
                leg = account.legs.setdefault(mid, Leg())
                old_q = leg.lots
                pre_equity, pre_surplus, pre_eligible, _ = self.health(who)
                if who == left:
                    require(account.cash-account.reserved >= fee, "unfunded fee")
                    account.cash -= fee
                    m.fees += fee
                    m.lifetime_fees += fee
                leg.fill(change, fill_price, m.index)
                require(abs(leg.lots) <= 10**8, "post position size")
                equity, surplus, eligible, im = self.health(who)
                reduces = old_q * leg.lots >= 0 and abs(leg.lots) < abs(old_q)
                if restricted:
                    risk_equity, risk_surplus = self.monitored_health(who)
                    require(reduces and surplus >= pre_surplus and risk_surplus >= pre_risk[1]
                            and min(0, risk_equity) >= min(0, pre_risk[0])
                            and min(0, equity) >= min(0, pre_equity) and min(0, eligible) >= min(0, pre_eligible),
                            "restricted risk increase or unsafe reduction")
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
            who = args[0]
            mid = self.accounts[who].isolated_market
            if mid is not None and not self.markets[mid].restricted:
                require(self.health(who)[0] >= 0, "record verified isolated deficit before collection")
            self._collect(who, recognize_open=True)
            return
        if op in ("pay", "pay_as"):
            # "pay" is the claimant's own authenticated action in existing fixtures.
            if op == "pay":
                who, mid, requested, minimum = args
                signer = who
            else:
                signer, who, mid, requested, minimum = args
            grant = self.accounts[who].payment_delegate
            require(signer == who or grant and signer == grant[0] and self.time < grant[1],
                    "claimant or payment delegate required")
            require(0 <= minimum <= requested, "invalid minimum")
            a, m = self.accounts[who], self.markets[mid]
            require(not m.restricted, "default gate")
            # Non-target legs are check-only. Caller must supply a collect action if needed.
            for other, leg in a.legs.items():
                checked = leg if other == mid else deepcopy(leg)
                checked.prepare(self.markets[other])
                require(other == mid or checked == leg, "prepare non-target settlement leg first")
                require(checked.trading + checked.funding >= 0, "unresolved negative obligation")
            l = a.legs[mid]
            atoms = min(requested, (l.trading + l.funding) // SCALE, m.pool)
            require(atoms >= minimum, "insufficient eligible pool or claim")
            l.apply_payment(atoms)
            a.cash += atoms
            m.pool -= atoms
            return
        raise Rejected("unsupported action")
