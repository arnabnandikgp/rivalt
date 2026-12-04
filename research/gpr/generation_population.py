"""Whole-generation economic incidence on synthetic, reconciled population snapshots."""

import json
from fractions import Fraction

from generation_close import GenerationBook, book
from ledger import Account, Leg, SCALE


def trial(bankrupt, healthy_pairs, lots):
    venue = GenerationBook({1: 98 * SCALE})
    market = venue.markets[1]
    market.im, market.mm = 30, 15

    def add(name, qty, cash):
        venue.sequence += 1
        venue.accounts[name] = Account(
            cash=cash,
            isolated_market=1,
            owner=name,
            legs={1: Leg(lots=qty, entry=Fraction(100 * SCALE))},
        )
        venue.transfers.append((venue.sequence, "deposit", name, cash))
        venue.vault += cash

    for i in range(bankrupt):
        add("debtor-" + str(i), lots, lots)
        add("opposite-" + str(i), -lots, 10 * lots)
    for i in range(healthy_pairs):
        add("long-" + str(i), lots, 10 * lots)
        add("short-" + str(i), -lots, 10 * lots)
    venue.audit()
    total_deficit = sum(max(0, -venue.health(name)[0]) for name in venue.accounts)
    assert total_deficit == bankrupt * lots * SCALE
    vault = venue.vault
    venue.apply("record_default", "debtor-0", 1)
    venue.apply("research_close_generation", 1, 1, "debtor-0", 98 * SCALE, 0)
    assert venue.vault == vault and venue.markets[1].pool == 0
    for name, a in venue.accounts.items():
        leg = a.legs[1]
        assert leg.lots == 0 and leg.funding == 0
        assert (
            leg.trading
            == (2 if name.startswith(("short-", "opposite-")) else -2) * lots * SCALE
        )
        assert a.cash == (1 if name.startswith("debtor-") else 10) * lots
    return {
        "bankrupt_accounts": bankrupt,
        "healthy_accounts_forced_closed": bankrupt + 2 * healthy_pairs,
        "bankrupt_lots": bankrupt * lots,
        "healthy_lots_forced_closed": (bankrupt + 2 * healthy_pairs) * lots,
        "verified_initiating_cases": len(venue.default_evidence),
        "deficit_atoms_before_collection": int(total_deficit // SCALE),
        "funded_pool_after_exposure_close": 0,
        "gross_lots_after": sum(abs(a.legs[1].lots) for a in venue.accounts.values()),
    }


def independent_markets():
    venue = book(1, 1, 1)
    # Each account belongs to one independent market. Keep the ETH case pending.
    actions = []
    for mid in range(2, 101):
        left, right = f"long-{mid}", f"short-{mid}"
        for who in (left, right):
            actions.extend([("create_isolated", who, mid), ("deposit", who, 100)])
        actions.extend(
            [
                ("fill", left, right, mid, 1, 100 * SCALE, 0),
                ("finalized_funding_epoch", mid, 1),
                ("mark", mid, 101 * SCALE, SCALE // 4),
                ("withdraw", left, 1),
            ]
        )
    venue.apply_atomic(actions)
    before = {mid: venue.totals()[mid] for mid in (2, 100)}
    venue.apply("research_close_generation", 1, 1, "debtor", 98 * SCALE, SCALE // 4)
    for mid in range(2, 101):
        # One whole atom funds the quarter-atom debt and three quarters of dust.
        # The second atom is the signed withdrawal.
        assert venue.accounts[f"long-{mid}"].cash == 98
        assert (
            venue.markets[mid].pool_fraction == SCALE // 4
            and venue.markets[mid].dust == 3 * SCALE // 4
        )
        assert venue.accounts[f"long-{mid}"].legs[mid].lots == 1
        assert venue.accounts[f"short-{mid}"].legs[mid].lots == -1
        assert (
            venue.markets[mid].funding_epoch == 1 and not venue.markets[mid].restricted
        )
    assert venue.markets[1].restricted
    assert all(venue.totals()[mid] == terms for mid, terms in before.items())
    return {
        "markets": 100,
        "pending": 1,
        "peer_trades": 99,
        "peer_withdrawals": 99,
        "peer_funding_boundaries": 99,
        "peer_open_lots_preserved": 198,
    }


if __name__ == "__main__":
    print(
        json.dumps(
            {
                "scope": "Independent host ledger initialized from complete matched positions and traced deposits. One recorded case initiates the full-generation comparator. The fixture separately counts every negative-equity account. No group insurance or SVM measurement.",
                "independent_markets": independent_markets(),
                "trials": [trial(1, 49, 1000), trial(1, 49999, 1), trial(10000, 0, 1)],
            },
            indent=2,
        )
    )
