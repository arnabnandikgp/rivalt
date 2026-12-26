"""Full-ledger recovery oracle. Reports facts only and never changes market policy."""
from dataclasses import dataclass

from ledger import SCALE, require


@dataclass(frozen=True)
class RecoveryReport:
    market: int
    epoch: int
    policy: int
    isolated: bool
    cross_holds: int
    open_accounts: int
    gross_lots: int
    credit_units: int
    debt_units: int
    available_units: int
    insurance_held_units: int
    drawable_atoms: int
    blockers: frozenset[str]

    @property
    def restricted(self):
        return self.isolated or self.cross_holds > 0

    @property
    def reconciled(self):
        # A positive result is financial evidence, never permission to pay or trade.
        return self.restricted and not self.blockers


def inspect_market(w, mid):
    """Deliberately scan the complete reference book instead of relying on a registry."""
    w.audit()
    m = w.markets[mid]
    blockers = set()
    gross = active = credit = debt = 0
    for name, account in w.accounts.items():
        if mid not in account.legs and account.isolated_market != mid:
            continue
        if account.reserved:
            blockers.add("reservation")
        if w.lane_fractions.get(name, 0):
            blockers.add("fraction")
        if mid not in account.legs:
            continue
        leg = account.legs[mid]
        gross += abs(leg.lots)
        active += int(leg.lots != 0)
        claim = leg.claim(m)
        require(int(claim) == claim, "inexact claim")
        credit += max(0, int(claim))
        debt += max(0, -int(claim))
        if claim % SCALE:
            blockers.add("fraction")
        if account.isolated_market is None and (claim or leg.lots):
            # An isolated close cannot discharge a portfolio's other dependencies.
            blockers.add("cross portfolio")

    if any(o["open"] and o["mid"] == mid for o in getattr(w, "orders", {}).values()):
        blockers.add("order")
    holds = sum(mid in markets for markets in getattr(w, "debtor_markets", {}).values())
    require(bool(m.restricted or holds) == w.market_restricted(mid), "unclassified hold")
    if holds:
        blockers.add("cross hold")
    if active:
        blockers.add("exposure")
    if debt:
        blockers.add("debt")
    available = m.pool * SCALE + m.pool_fraction
    if available != credit:
        blockers.add("pool")
    if m.pool_fraction or m.dust:
        blockers.add("fraction")
    if w.held_for_insurance(mid):
        blockers.add("insurance liability")
    for (market, _, _), case in w.resolution_cases.items():
        if market == mid and (not case["written"] or case["insured"] != case["face"]):
            blockers.add("unresolved writeoff")

    # Surplus and refunded atoms cannot replenish this epoch's gross allowance.
    remaining = m.insurance_limit - w.gross_draws(mid, m.funding_epoch)
    require(remaining >= 0 and m.insurance_vault >= m.insurance_funded, "insurance journal")
    return RecoveryReport(mid, m.default_epoch, m.policy_revision, m.restricted, holds,
                          active, gross, credit, debt, available, w.held_for_insurance(mid),
                          min(m.insurance_funded, remaining), frozenset(blockers))
