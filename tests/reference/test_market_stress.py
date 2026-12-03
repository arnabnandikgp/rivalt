"""A09–A12. All financial commits use the independent ledger's three audits."""
from copy import deepcopy
from fractions import Fraction
import unittest

from funding import integrated, fine_increment, FINE
from ledger import Ledger, Rejected, SCALE as S
from receipts import Member, ReceiptMarket
from test_adl import AuthorizedPairLedger


class MarketStress(unittest.TestCase):
    def refused(self, world, reason, *action):
        before = deepcopy(world.__dict__)
        with self.assertRaisesRegex(Rejected, reason):
            world.apply(*action)
        self.assertEqual(before, world.__dict__)

    def test_correlated_losses_exhaust_each_markets_own_resources(self):
        w = Ledger({mid: 100*S for mid in (0, 1, 2)})
        w.apply("deposit", "unrelated", 60)
        for mid in (0, 1):
            maker, backer, short = (s + str(mid) for s in ("maker", "backer", "short"))
            w.apply("deposit", maker, 11)
            w.apply("deposit", backer, 12)
            w.apply("deposit", short, 100)
            w.apply("configure_exposure_budget", mid, 2, 0)
            w.apply("commit_maker_lane", maker, maker, "lane"+str(mid), mid, 11, 1, 0)
            w.apply("commit_backstop", backer, backer, "receiver"+str(mid), mid, 12, 1, 0, 10)
            w.apply("fill", short, "lane"+str(mid), mid, -1, 100*S, 2)
        for mid in (0, 1):
            w.apply("mark", mid, 86*S, 2*S)
            self.assertEqual(w.health("lane"+str(mid))[0], -5*S)
            w.apply("record_default", "lane"+str(mid), mid)
        w.apply("set_initial_insurance_limit", 0, 5)
        w.apply("insurance_top_up", 0, 5)
        w.apply("takeover", 0, "lane0", "receiver0")
        self.refused(w, "insufficient funded insurance", "takeover", 1, "lane1", "receiver1")
        self.assertEqual(w.accounts["lane1"].legs[1].lots, 1)
        self.assertEqual(w.accounts["receiver0"].legs[0].lots, 1)
        self.assertEqual((w.markets[0].pool, w.markets[0].insurance_vault), (16, 0))
        w.apply("mark", 0, 70*S, 3*S)
        self.assertEqual(w.health("receiver0")[0], -5*S)
        self.refused(w, "separate funded isolated receiver", "takeover", 0, "receiver0", "receiver1")
        self.assertEqual([e[-1] for e in w.default_evidence], [5*S, 5*S])
        self.assertFalse(w.market_restricted(2))
        w.apply("withdraw", "unrelated", 60)
        self.assertEqual(w.accounts["unrelated"].cash, 0)
        w.apply("set_initial_insurance_limit", 1, 5)
        w.apply("insurance_top_up", 1, 5)
        w.apply("takeover", 1, "lane1", "receiver1")
        self.assertEqual([t["deficit"] for t in w.takeovers], [5*S, 5*S])
        self.assertEqual(w.accounts["receiver0"].legs[0].lots, 1)

    def test_gap_and_keeper_restart_preserve_32_generations(self):
        def fresh():
            return ReceiptMarket([], Member("receiver", 0, 0, 0, 0, 1_000_000),
                                 60_000*S, 0, 0, 0, 32)
        book, history = fresh(), []
        def commit(*action):
            book.apply(*action)
            history.append(action)
        for generation in range(1, 33):
            who = f"member-{generation}"
            commit("mark", 60_000*S, 0)
            # The fee is 12 atoms. Exactly 30,000 funded atoms remain at entry.
            commit("open_pair", who, 1, 30_012, 6000)
            commit("mark", 30_002*S, 0)
            commit("commit", generation, 30_000*S, 30_001*S)
            if generation % 2 == 0:
                commit("materialize", generation, who)
        # Rebuild from committed actions after an outage which lost the last acknowledgement.
        resumed = fresh()
        for action in history:
            resumed.apply(*action)
        self.assertEqual(resumed.__dict__, book.__dict__)
        self.refused(resumed, "stale generation", "commit", 32, 30_000*S, 30_001*S)
        self.refused(resumed, "generation", "materialize", 31, "member-32")
        for generation in range(32, 0, -1):
            if generation % 2:
                resumed.apply("materialize", generation, f"member-{generation}")
            resumed.apply("finalize", generation)
        self.assertEqual(resumed.receiver.q, 32)
        self.assertEqual(resumed.released, {f"member-{i}": 2*S for i in range(1, 33)})
        self.assertEqual(resumed.stale, {})
        self.assertTrue(all(r["closed"] for r in resumed.receipts.values()))
        resumed.audit()

    def test_trusted_report_bound_and_omission(self):
        oracle = 100*S
        for deviation in (-25, 0, 25):
            # An attestor at the 25% deviation bound can bias both published sides.
            value = (100+deviation)*S
            reports = [(t, oracle, value, value) for t in range(0, 3600, 30)]
            weighted, covered = integrated(reports, 3600, 30)
            self.assertEqual(covered, 3600)
            self.assertEqual(weighted, Fraction(covered * deviation, 100))
            ticks, unused = fine_increment(weighted, covered, oracle, 3600, 100)
            self.assertEqual((ticks, unused), ((deviation // 25)*S*FINE, 0))
            w = Ledger({0: oracle})
            for who in ("long", "short"):
                w.apply("deposit", who, 100)
            w.apply("fill", "long", "short", 0, 1, oracle, 0)
            w.apply("mark", 0, oracle, ticks//FINE)
            self.assertEqual(w.markets[0].price, oracle)
            self.assertEqual([w.accounts[k].legs[0].claim(w.markets[0]) for k in ("long","short")],
                             [-ticks//FINE, ticks//FINE])
            _, sparse = integrated(reports[::2], 3600, 30)
            self.assertEqual(sparse, 1800)
            self.assertLess(5*sparse, 4*3600)

    def test_competing_claimants_cannot_be_partially_adled_or_paid_from_restricted_pool(self):
        w = AuthorizedPairLedger({1: 100*S})
        for who, amount in (("debtor", 80), ("first", 100), ("last", 100)):
            w.apply("create_isolated", who, 1)
            w.apply("deposit", who, amount)
        for who in ("first", "last"):
            w.apply("fill", who, "debtor", 1, 1, 100*S, 0)
        w.apply("mark", 1, 150*S, 0)
        w.apply("record_default", "debtor", 1)
        for who in ("first", "last"):
            self.refused(w, "full", "authorized_full_pair", 1, "debtor", who)
        # Willing counterparties close at mark. Both creditors have a flat 50-atom claim.
        for who in ("first", "last"):
            w.apply("fill", who, "debtor", 1, -1, 150*S, 0)
        w.apply("collect", "debtor")
        self.assertEqual(w.markets[1].pool, 80)
        for who in ("last", "first"):
            self.refused(w, "default gate", "pay", who, 1, 50, 1)
        w.apply("writeoff_flat", 1, 1, "debtor")
        for who in ("first", "last"):
            self.refused(w, "complete sole flat claimant", "impair_only_claim", 1, 1, "debtor", who)
            self.assertEqual(w.accounts[who].legs[1].claim(w.markets[1]), 50*S)
            self.assertEqual(w.accounts[who].cash, 100)
        self.assertEqual(w.markets[1].pool, 80)
