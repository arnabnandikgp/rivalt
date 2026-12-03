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
    owner: str | None = None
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
    funding_epoch: int = 0
    exposure_limit: int = 0
    ordinary_assigned: int = 0
    insurance_limit: int = 0
    insurance_refund: int = 0  # source-owned subatoms still physically in clearing
    restricted: bool = False
    default_epoch: int = 0
    policy_revision: int = 1


@dataclass(frozen=True)
class Journal:
    sequence: int
    market: int
    reason: str
    atoms: int | Fraction

    def adjustment(self):
        signs = {"external_recovery": 1, "insurance_draw": 1, "insurance_refund": -1,
                 "debt_writeoff": -1, "claim_impairment": 1}
        require(self.reason in signs and self.atoms > 0, "unknown or empty journal reason")
        return signs[self.reason] * self.atoms * SCALE


class Ledger:
    def __init__(self, markets):
        self.markets = {i: Market(price) for i, price in markets.items()}
        self.accounts = {}
        self.vault = self.surplus = self.sequence = 0
        self.time = 0
        self.default_evidence = []
        self.insurance_movements = []
        self.resolution_cases = {}
        self.claim_cancellations = []
        self.insurance_draw_epochs = []
        self.backstops = {}
        self.maker_lanes = {}
        self.lane_fractions = {}
        self.lane_collections = []
        self.retired_lane_fractions = {}
        self.takeovers = []
        self.residual_fractions = {}
        self.funded_residual_cash = {}
        self.journal = []
        self.transfers = []  # independent physical movement log
        self.audit()

    def held_for_insurance(self, mid):
        return (self.markets[mid].insurance_refund +
                sum(case['held'] for (market, _, _), case in self.resolution_cases.items() if market == mid))

    def totals(self):
        result = {}
        for mid, market in self.markets.items():
            legs = [a.legs[mid] for a in self.accounts.values() if mid in a.legs]
            signed = sum(l.claim(market) for l in legs)
            journal = sum(j.adjustment() for j in self.journal if j.market == mid)
            result[mid] = (sum(l.lots for l in legs), signed, market.pool * SCALE + market.pool_fraction + self.held_for_insurance(mid), journal)
        return result

    def audit(self):
        require(all(0 <= a.reserved <= a.cash for a in self.accounts.values()), "invalid cash")
        require(all(type(m.maker_stress_bps) is int and 0 <= m.maker_stress_bps <= BPS for m in self.markets.values()), "invalid maker stress rate")
        require(all(m.pool >= 0 and m.fees >= 0 and m.price > 0 for m in self.markets.values()), "invalid market")
        allocations = sum(a.cash for a in self.accounts.values()) + sum(m.pool + m.fees for m in self.markets.values())
        fractions = sum(m.pool_fraction + m.dust + self.held_for_insurance(mid) for mid, m in self.markets.items())
        require(all(0 <= m.pool_fraction < SCALE and m.dust >= 0 for m in self.markets.values()), "dust buckets")
        allocations += sum(self.funded_residual_cash.values())
        fractions += sum(self.residual_fractions.values()) + sum(self.lane_fractions.values())
        for lane in set(self.lane_fractions) | set(self.retired_lane_fractions) | {r["trader"] for r in self.takeovers if r["committed_lane"]}:
            closures = [r for r in self.takeovers if r["trader"] == lane and r["committed_lane"]]
            last = closures[-1] if closures else {"seq": 0, "residual": 0}
            spent = sum(after - before for seq, identity, before, after in self.lane_collections
                        if identity == lane and seq > last["seq"])
            expected = last["residual"] % SCALE - spent
            require(0 <= expected < SCALE, "lane fraction spent beyond backing")
            if lane in self.retired_lane_fractions:
                require(lane not in self.lane_fractions and self.retired_lane_fractions[lane] == expected, "retired lane residual provenance")
            else:
                require(self.lane_fractions.get(lane, 0) == expected, "committed lane residual provenance")
        for owner in set(self.residual_fractions) | set(self.funded_residual_cash) | {row["owner"] for row in self.takeovers}:
            owed = sum(row["residual"] for row in self.takeovers if row["owner"] == owner and not row["committed_lane"])
            owed += sum(units for lane, units in self.retired_lane_fractions.items() if self.accounts[lane].owner == owner)
            withdrawn = -sum(amount for _, op, key, amount in self.transfers if op == "withdraw_residual" and key == owner)
            whole, fraction = divmod(owed, SCALE)
            require(self.funded_residual_cash.get(owner, 0) == whole - withdrawn >= 0
                    and self.residual_fractions.get(owner, 0) == fraction, "trader residual provenance")
        require((self.vault - allocations - self.surplus) * SCALE == fractions, "funded allocations")
        require(self.vault == sum(amount for _, _, _, amount in self.transfers), "custody movements")
        sweeps = [(s, mid, -a) for s, op, mid, a in self.transfers if op == "sweep"]
        require(sweeps == [(s, mid, a) for s, op, mid, a in self.insurance_movements if op == "sweep"],
                "fee sweep transfer pairing")
        for mid, m in self.markets.items():
            committed = sum(c["limit"] for lanes in (self.backstops, self.maker_lanes) for addr, c in lanes.items() if self.accounts[addr].isolated_market == mid)
            require(0 <= m.ordinary_assigned <= m.exposure_limit - committed, "exclusive market exposure budget")
            receipts = [(op, a) for _, op, i, a in self.insurance_movements if i == mid]
            require(m.insurance_vault == sum(a for _, a in receipts) == m.insurance_funded + m.insurance_surplus,
                    "insurance physical custody")
            require(m.insurance_funded == sum(a for op, a in receipts if op != "insurance_surplus"),
                    "insurance reserve provenance")
            require(m.swept_fees == sum(a for op, a in receipts if op == "sweep")
                    and 0 <= m.swept_fees <= m.lifetime_fees // 4
                    and m.fees + m.swept_fees == m.lifetime_fees, "originating market fee allocation")
        sources = [(s, m, "external_recovery" if op == "recovery" else op, abs(a))
                   for s, op, m, a in self.transfers if op in ("recovery", "insurance_draw", "insurance_refund")]
        cancellations = [(s, m, op, Fraction(abs(after-before), SCALE))
                         for s, m, op, _, before, after in self.claim_cancellations]
        postings = [(j.sequence, j.market, j.reason, j.atoms) for j in self.journal]
        require([j.sequence for j in self.journal] == sorted(j.sequence for j in self.journal)
                and sorted(sources + cancellations) == sorted(postings), "journal provenance")
        insurance_flows = [(s, op, m, -a) for s, op, m, a in self.transfers if op in ("insurance_draw","insurance_refund")]
        require(insurance_flows == [entry for entry in self.insurance_movements if entry[1] in ("insurance_draw","insurance_refund")],
                "insurance clearing transfer pairing")
        tagged_draws = [(seq,mid,amount) for seq,mid,_,amount in self.insurance_draw_epochs]
        require(tagged_draws == [(seq,mid,amount) for seq,op,mid,amount in self.transfers if op == "insurance_draw"],
                "gross draw history")
        for mid, market in self.markets.items():
            for epoch in {e for _,i,e,_ in self.insurance_draw_epochs if i == mid}:
                require(self.gross_draws(mid,epoch) <= market.insurance_limit, "gross funding-epoch limit")
            require(0 <= market.insurance_refund < SCALE, "whole insurance refund remains unpaid")
            issued = sum(a for _, op, m, a in self.transfers if op in ("insurance_draw","insurance_refund") and m == mid)
            cost = sum(c["insured"] for (market_id, _, _), c in self.resolution_cases.items() if market_id == mid)
            cost += sum(row["deficit"] for row in self.takeovers if row["market"] == mid)
            require(issued * SCALE == cost + self.held_for_insurance(mid), "insurance source entitlement")
        for (mid, epoch, who), case in self.resolution_cases.items():
            require(epoch == self.markets[mid].default_epoch and case["held"] >= 0 and
                    case["insured"] + case["impaired"] <= case["face"], "duplicate or out-of-epoch resolution")
            takeover_sequences = {row["seq"] for row in self.takeovers}
            actual = sum(abs(after-before) for seq, m, op, account, before, after in self.claim_cancellations
                         if m == mid and account == who and op == "debt_writeoff" and seq not in takeover_sequences)
            require(actual == (case["face"] if case["written"] else 0), "debt cancellation provenance")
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
        funded = a.cash * SCALE + self.lane_fractions.get(who, 0)
        equity = funded
        eligible = funded - a.reserved * SCALE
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

    def market_restricted(self, mid):
        return self.markets[mid].restricted

    def monitored_health(self, who, recovery=Fraction(0)):
        require(0 <= recovery <= 1, "invalid recovery valuation")
        equity, surplus, _, _ = self.health(who)
        withheld = sum(max(0, leg.claim(self.markets[mid])) for mid, leg in self.accounts[who].legs.items()
                       if self.market_restricted(mid))
        discount = withheld * (1 - recovery)
        return equity - discount, surplus - discount

    def depends_on_restriction(self, who):
        return any(self.market_restricted(mid) and (leg.lots or leg.trading or leg.funding)
                   for mid, leg in self.accounts[who].legs.items())

    def withdrawable(self, who):
        if who in self.backstops or who in self.maker_lanes:
            return 0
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
        if account.isolated_market is None:
            debts = [(mid, max(0, -leg.trading - leg.funding)) for mid, leg in sorted(account.legs.items())]
            total = Fraction(sum(debt for _, debt in debts), SCALE)
            rounded = ceil(total) if all_flat or not recognize_open else floor(total)
            atoms = min(account.cash - account.reserved, rounded)
            account.cash -= atoms
            remaining = atoms * SCALE
            for mid, debt in debts:
                credit = min(remaining, debt)
                if credit:
                    market = self.markets[mid]
                    account.legs[mid].apply_subatoms(-credit)
                    whole, market.pool_fraction = divmod(market.pool_fraction + credit, SCALE)
                    market.pool += whole
                    remaining -= credit
                    last = market
            if remaining:
                last.dust += remaining
            return
        for mid, leg in sorted(account.legs.items()):
            market = self.markets[mid]
            debt = max(0, -leg.trading - leg.funding)
            amount = min(account.cash - account.reserved, floor(Fraction(debt, SCALE)))
            leg.apply_payment(-amount)
            account.cash -= amount
            market.pool += amount
            fraction = debt - amount * SCALE
            from_lane = min(self.lane_fractions.get(who, 0), fraction)
            if from_lane:
                before = leg.trading + leg.funding
                leg.apply_subatoms(-from_lane)
                self.lane_collections.append((self.sequence, who, before, leg.trading + leg.funding))
                self.lane_fractions[who] -= from_lane
                whole, market.pool_fraction = divmod(market.pool_fraction + from_lane, SCALE)
                market.pool += whole
                fraction -= from_lane
            if (all_flat or not recognize_open) and account.cash > account.reserved and 0 < fraction < SCALE:
                leg.apply_subatoms(-fraction)
                account.cash -= 1
                whole, market.pool_fraction = divmod(market.pool_fraction + fraction, SCALE)
                market.pool += whole
                market.dust += SCALE - fraction

    def gross_draws(self, mid, epoch):
        return sum(amount for _,market,funding_epoch,amount in self.insurance_draw_epochs
                   if market == mid and funding_epoch == epoch)

    def _insurance_transfer(self, mid, into_clearing):
        m = self.markets[mid]
        kind = "insurance_draw" if into_clearing > 0 else "insurance_refund"
        self.vault += into_clearing
        if into_clearing > 0:
            self.insurance_draw_epochs.append((self.sequence, mid, m.funding_epoch, into_clearing))
        m.insurance_vault -= into_clearing
        m.insurance_funded -= into_clearing
        self.transfers.append((self.sequence, kind, mid, into_clearing))
        self.insurance_movements.append((self.sequence, kind, mid, -into_clearing))
        self.journal.append(Journal(self.sequence, mid, kind, abs(into_clearing)))

    def _cancel_claim(self, mid, op, who, before, after):
        self.claim_cancellations.append((self.sequence, mid, op, who, before, after))
        self.journal.append(Journal(self.sequence, mid, op, Fraction(abs(after-before), SCALE)))

    def _credit_owner_residual(self, owner, units):
        if units:
            whole, carry = divmod(self.residual_fractions.get(owner, 0) + units, SCALE)
            self.residual_fractions[owner] = carry
            self.funded_residual_cash[owner] = self.funded_residual_cash.get(owner, 0) + whole

    def _retire_capital(self, lane, source):
        account = self.accounts[lane]
        self.accounts[source].cash += account.cash
        account.cash = 0
        carry = self.lane_fractions.pop(lane, 0)
        self.retired_lane_fractions[lane] = carry
        self._credit_owner_residual(account.owner, carry)

    def _takeover(self, mid, who, receiver):
        m, trader, backstop = self.markets[mid], self.accounts[who], self.accounts[receiver]
        capacity = self.backstops.get(receiver)
        require(who != receiver and trader.isolated_market == mid and capacity
                and backstop.isolated_market == mid, "separate funded isolated receiver required")
        require(capacity["exit_time"] is None or self.time < capacity["exit_time"], "notice effective")
        require(not (self.backstops.get(who) or self.maker_lanes.get(who) or {}).get("reserved_base", 0), "outstanding takeover reservations")
        require(trader.reserved == 0, "cancel live orders before takeover")
        old = trader.legs.get(mid)
        require(old and old.lots != 0, "no transferable position")
        equity, normal_surplus, _, _ = self.health(who)
        require(normal_surplus <= 0, "healthy under full face-value maintenance")
        transferred = old.lots
        previous = old.claim(m)
        risk = backstop.legs.setdefault(mid, Leg())
        risk.fill(transferred, m.price, m.index)
        _, _, eligible, im = self.health(receiver)
        require(abs(risk.lots) + capacity["reserved_base"] <= capacity["limit"], "receiver capacity")
        require(eligible >= (ceil(im / SCALE) + capacity["stress"]) * SCALE, "receiver funded margin")
        old.fill(-transferred, m.price, m.index)
        old.net_realized()
        require(old.lots == 0 and old.claim(m) == previous, "marked close amount")
        available = m.pool * SCALE + m.pool_fraction
        frozen = previous if self.market_restricted(mid) and previous > 0 else 0
        if previous > 0 and not frozen:
            require(available >= previous, "insufficient funded market pool for the residual")
            old.apply_subatoms(previous)
            available -= previous
        elif previous < 0:
            collected = min(-previous, trader.cash * SCALE + self.lane_fractions.get(who, 0))
            old.apply_subatoms(-collected)
            available += collected
        residual = max(0, equity - frozen)
        deficit = max(0, -old.claim(m))
        require(deficit == max(0, -equity), "remaining post-collection debt")
        if deficit:
            gross = ceil(Fraction(deficit, SCALE))
            allowance = m.insurance_limit - self.gross_draws(mid, m.funding_epoch)
            require(gross <= min(m.insurance_funded, allowance), "insufficient funded insurance")
            self._insurance_transfer(mid, gross)
            available += deficit
            refund, m.insurance_refund = divmod(m.insurance_refund + gross * SCALE - deficit, SCALE)
            if refund:
                self._insurance_transfer(mid, -refund)
            before = old.claim(m)
            old.trading = old.funding = 0
            self._cancel_claim(mid, "debt_writeoff", who, before, old.claim(m))
        m.pool, m.pool_fraction = divmod(available, SCALE)
        trader.cash = 0
        owner = trader.owner
        committed_lane = who in self.backstops or who in self.maker_lanes
        if committed_lane:
            trader.cash, self.lane_fractions[who] = divmod(residual, SCALE)
        else:
            self._credit_owner_residual(owner, residual)
        self.takeovers.append(dict(seq=self.sequence, market=mid, owner=owner, trader=who, receiver=receiver,
                                   lots=transferred, price=m.price, index=m.index,
                                   residual=residual, committed_lane=committed_lane, deficit=deficit, frozen=frozen,
                                   claim_epoch=m.default_epoch if frozen else None))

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
            who, mid, *owner = args
            require(who not in self.accounts and mid in self.markets and len(owner) <= 1, "fresh isolated identity")
            self.accounts[who] = Account(isolated_market=mid, owner=owner[0] if owner else who)
            return
        if op == "configure_exposure_budget":
            mid, total, ordinary_assigned = args
            require(0 <= ordinary_assigned <= total <= 10**8, "invalid market exposure budget")
            self.markets[mid].exposure_limit = total
            self.markets[mid].ordinary_assigned = ordinary_assigned
            return
        if op in ("commit_backstop", "commit_maker_lane"):
            if op == "commit_backstop":
                signer, source, receiver, mid, amount, limit, stress, cooldown = args
                require(cooldown > 0, "invalid backstop cooldown")
            else:
                signer, source, receiver, mid, amount, limit, stress = args
                cooldown = None
            root = self.accounts[source]
            require(signer == source and root.isolated_market is None and not root.legs and
                    root.cash - root.reserved >= amount > 0, "unencumbered source and consent required")
            require(mid in self.markets and receiver not in self.accounts and 0 < limit <= 10**8
                    and 0 <= stress <= amount, "invalid capital commitment")
            root.cash -= amount
            self.accounts[receiver] = Account(cash=amount, isolated_market=mid, owner=signer)
            lanes = self.backstops if op == "commit_backstop" else self.maker_lanes
            lanes[receiver] = dict(limit=limit, reserved_base=0, stress=stress, source=source,
                                            cooldown=cooldown, exit_time=None)
            return
        if op == "retire_maker_lane":
            signer, lane = args
            cap, account = self.maker_lanes[lane], self.accounts[lane]
            require(cap["source"] == signer and not cap["reserved_base"] and account.reserved == 0 and
                    all(not (leg.lots or leg.trading or leg.funding) for leg in account.legs.values()),
                    "maker lane still committed")
            self._retire_capital(lane, signer)
            del self.maker_lanes[lane]
            return
        if op == "notice_backstop":
            signer, receiver = args
            cap = self.backstops[receiver]
            require(cap["source"] == signer and cap["exit_time"] is None, "owner and fresh notice required")
            cap["exit_time"] = self.time + cap["cooldown"]
            return
        if op == "release_backstop":
            signer, receiver = args
            cap, account = self.backstops[receiver], self.accounts[receiver]
            require(cap["source"] == signer and cap["exit_time"] is not None
                    and self.time >= cap["exit_time"], "owner and completed cooldown required")
            require(account.reserved == 0 and not cap["reserved_base"] and all(
                not (leg.lots or leg.trading or leg.funding) for leg in account.legs.values()),
                "backstop still has obligations")
            self._retire_capital(receiver, signer)
            del self.backstops[receiver]
            return
        if op == "takeover":
            self._takeover(*args)
            return
        if op == "withdraw_residual":
            signer, owner, amount = args
            require(signer == owner and 0 < amount <= self.funded_residual_cash.get(owner, 0),
                    "funded trader residual required")
            self.funded_residual_cash[owner] -= amount
            self.vault -= amount
            self.transfers.append((self.sequence, op, owner, -amount))
            return
        if op == "record_default":
            who, mid = args
            a = self.accounts[who]
            m = self.markets[mid]
            require(a.isolated_market == mid and mid in a.legs, "isolated evidence required")
            require(not m.restricted, "already restricted")
            equity = a.cash * SCALE + self.lane_fractions.get(who, 0) + a.legs[mid].claim(m)
            require(equity < 0, "nonnegative isolated equity")
            m.default_epoch += 1
            m.policy_revision += 1
            m.restricted = True
            self.default_evidence.append((self.sequence, mid, m.default_epoch, m.policy_revision, who, -equity))
            return
        if op == "set_initial_insurance_limit":
            mid, limit = args
            require(not any(m == mid for _,m,_,_ in self.insurance_draw_epochs) and 0 <= limit <= 10**15, "initial draw cap")
            self.markets[mid].insurance_limit = limit
            return
        if op == "finalized_funding_epoch":
            mid, epoch = args
            require(epoch == self.markets[mid].funding_epoch+1, "nonsequential finalized funding epoch")
            self.markets[mid].funding_epoch = epoch
            return
        if op in ("reserve_insurance", "writeoff_flat", "settle_insurance", "impair_only_claim"):
            # Pure P06 verification of resolution arithmetic. Calls are absent from the program ABI.
            mid, epoch, who, *extra = args
            m, debtor = self.markets[mid], self.accounts[who]
            require(m.restricted and m.default_epoch == epoch and debtor.isolated_market == mid, "verified isolated epoch")
            leg = debtor.legs[mid]
            require(leg.lots == 0 and debtor.cash == 0 and self.lane_fractions.get(who, 0) == 0,
                    "exhausted flat debtor required")
            key = (mid, epoch, who)
            face = -leg.claim(m)
            if key not in self.resolution_cases:
                require(face > 0, "no unpaid debt")
                self.resolution_cases[key] = dict(face=face, held=0, written=False, insured=0, impaired=0)
            case = self.resolution_cases[key]
            if op == "reserve_insurance":
                # The test driver supplies the upper bound. Cohort certification is a later gate.
                (bound,) = extra
                require(not case["written"] and not case["held"] and bound >= face == case["face"] > 0,
                        "duplicate or insufficient deficit reservation")
                atoms = ceil(Fraction(bound, SCALE))
                allowance = m.insurance_limit-self.gross_draws(mid,m.funding_epoch)
                require(0 < atoms <= min(m.insurance_funded, allowance), "no full funded reservation")
                case["held"] = atoms * SCALE
                self._insurance_transfer(mid, atoms)
            elif op == "writeoff_flat":
                require(not case["written"] and face == case["face"], "already written or stale debt")
                before = leg.claim(m)
                leg.trading = leg.funding = 0
                case["written"] = True
                self._cancel_claim(mid, op="debt_writeoff", who=who, before=before, after=leg.claim(m))
            elif op == "settle_insurance":
                cost = case["face"]
                require(case["written"] and case["held"] >= cost > 0 and not (case["insured"] or case["impaired"]),
                        "no unused complete reservation")
                units = m.pool*SCALE + m.pool_fraction + cost
                m.pool, m.pool_fraction = divmod(units, SCALE)
                refund, m.insurance_refund = divmod(m.insurance_refund + case["held"] - cost, SCALE)
                case["held"], case["insured"] = 0, cost
                if refund:
                    self._insurance_transfer(mid, -refund)
            else:
                # No enumeration or haircut policy is enabled. Only a complete, sole flat
                # creditor has an unambiguous mathematical impairment in this test model.
                (creditor,) = extra
                require(case["written"] and not (case["held"] or case["insured"] or case["impaired"]), "already resolved")
                participants = [(owner, a.legs[mid]) for owner,a in self.accounts.items() if mid in a.legs]
                require(all(not l.lots for _,l in participants) and
                        [owner for owner,l in participants if l.claim(m) > 0] == [creditor], "complete sole flat claimant required")
                target = self.accounts[creditor].legs[mid]
                before = target.claim(m)
                require(before >= case["face"], "insufficient unpaid claim")
                target.net_realized()
                target.apply_subatoms(case["face"])
                case["impaired"] = case["face"]
                self._cancel_claim(mid, "claim_impairment", creditor, before, target.claim(m))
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
                require(key not in self.backstops, "backstop commitment is locked")
                require(key not in self.maker_lanes, "maker lane still committed")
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
                require(isinstance(price, int) and 1 <= price <= 10**15 and 0 < abs(quantity) <= 2*10**8, "fill bounds")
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
                require(who not in self.backstops, "backstop funds require the takeover path")
                if who in self.maker_lanes:
                    cap = self.maker_lanes[who]
                    require(who != left and abs(account.legs.get(mid, Leg()).lots + change) + cap["reserved_base"] <= cap["limit"],
                            "ordinary maker role or limit")
                require(account.isolated_market in (None, mid), "foreign isolated market")
                restricted = self.market_restricted(mid) or self.depends_on_restriction(who)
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
                    require(reduces, "restricted risk increase")
                extra = 0 if who == left or reduces else ceil(Fraction(
                    abs(leg.lots) * m.price * m.maker_stress_bps, BPS * SCALE))
                if eligible < (ceil(im / SCALE) + extra) * SCALE:
                    if restricted:
                        risk_equity, risk_surplus = self.monitored_health(who)
                        require(risk_surplus >= pre_risk[1] and min(0, risk_equity) >= min(0, pre_risk[0]),
                                "unsafe default-aware reduction below initial margin")
                    require(reduces and surplus >= pre_surplus and min(0, equity) >= min(0, pre_equity)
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
            require(not self.market_restricted(mid), "default gate")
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
