"""Independent reference for bounded cross liquidation with real funded receivers."""
from copy import deepcopy
from fractions import Fraction
from math import ceil
import unittest

from ledger import BPS, Ledger, Leg, Rejected, SCALE, require


class SessionLedger(Ledger):
    def __init__(self, markets):
        super().__init__(markets)
        self.sessions = {}
        self.serials = {}
        self.debtor_markets = {}

    def market_restricted(self, mid):
        return super().market_restricted(mid) or any(mid in holds for holds in self.debtor_markets.values())

    def debts(self, who):
        result = set()
        for mid, original in self.accounts[who].legs.items():
            leg = deepcopy(original)
            leg.prepare(self.markets[mid])
            if leg.trading + leg.funding < 0:
                result.add(mid)
        return result

    def _apply(self, op, args):
        if op in ("fill", "route"):
            if op == "fill":
                left, right, mid, quantity, _, _ = args
                changes = [(left, quantity), (right, -quantity)]
            else:
                left, mid, route, _ = args
                changes = [(left, sum(q for _,q,_ in route)), *((name,-q) for name,q,_ in route)]
            for who, delta in changes:
                if who in self.sessions:
                    old = self.accounts[who].legs.get(mid, Leg()).lots
                    require(old * delta < 0 and abs(delta) <= abs(old), "liquidation session lock")
        if op == "withdraw":
            require(args[0] not in self.sessions, "liquidation session lock")
        if op == "collect" and self.accounts[args[0]].isolated_market is None:
            require(args[0] not in self.sessions, "liquidation session lock")
            require(self.health(args[0])[0] >= 0, "record verified cross deficit before collection")
        if op not in ("begin_cross", "record_cross_deficit", "take_cross", "collect_cross", "finish_cross"):
            return super()._apply(op, args)
        who, serial, step, *rest = args
        a = self.accounts[who]
        require(a.isolated_market is None, "cross account required")
        economic, surplus, _, _ = self.health(who)
        active = [(mid, leg) for mid, leg in a.legs.items() if leg.lots]
        if op == "begin_cross":
            require(who not in self.sessions and serial == self.serials.get(who, 0) + 1 and step == 0,
                    "fresh session required")
            require(surplus <= 0 and (active or economic < 0), "exact normal maintenance required")
            self.serials[who] = serial
            self.sessions[who] = (serial, 0)
            self.debtor_markets[who] = self.debts(who) if economic < 0 else set()
            return
        require(self.sessions.get(who) == (serial, step), "stale session or step")
        if op == "record_cross_deficit":
            require(economic < 0, "verified full portfolio deficit required")
            require(self.debts(who) - self.debtor_markets[who], "no new debtor markets")
            self.debtor_markets[who] |= self.debts(who)
            self.sessions[who] = (serial, step + 1)
            return
        if op == "finish_cross":
            require(not active or surplus > 0, "live breach")
            if not active:
                require(not self.debts(who), "unresolved flat debt")
            require(not self.debtor_markets[who], "collect and reconcile default restrictions first")
            del self.debtor_markets[who]
            del self.sessions[who]
            return
        if economic < 0:
            require(self.debts(who) <= self.debtor_markets[who], "record newly verified debtor markets first")
        if op == "collect_cross":
            require(a.reserved == 0, "reserved cash")
            before = deepcopy(a.legs)
            self._collect(who, recognize_open=True)
            old_holds = self.debtor_markets[who]
            new_holds = old_holds & self.debts(who)
            changed = {mid for mid, leg in a.legs.items() if leg != before[mid]} | (old_holds - new_holds)
            require(changed and min(changed) == rest[0], "no actionable collection at this market")
            self.debtor_markets[who] = new_holds
            self.sessions[who] = (serial, step + 1)
            return
        mid, requested, recv = rest
        require(active and surplus <= 0 and a.reserved == 0, "no further forced transfer")
        def contribution(row):
            m, l = row
            book = self.markets[m]
            return l.claim(book) - Fraction(abs(l.lots) * book.price * book.mm, BPS), m
        selected, source = min(active, key=contribution)
        require(mid == selected and 0 < requested <= 10**8, "invalid selected leg or bound")
        m = self.markets[mid]
        cap = self.backstops.get(recv)
        require(cap and self.accounts[recv].isolated_market == mid and
                (cap["exit_time"] is None or self.time < cap["exit_time"]), "eligible funded receiver")
        # Reference simulation walks lots until the first positive surplus. No production formula is used.
        direction = 1 if source.lots > 0 else -1
        count = 0
        while count < requested and source.lots and self.health(who)[1] <= 0:
            source.fill(-direction, m.price, m.index)
            count += 1
        recipient = self.accounts[recv].legs.setdefault(mid, Leg())
        recipient.fill(direction * count, m.price, m.index)
        require(abs(recipient.lots) + cap["reserved_base"] <= cap["limit"], "receiver capacity")
        _, _, eligible, im = self.health(recv)
        require(eligible >= (ceil(im / SCALE) + cap["stress"]) * SCALE, "receiver admission")
        require(self.health(who)[0] == economic, "marked transfer changed face equity")
        self.sessions[who] = (serial, step + 1)


class CrossSessions(unittest.TestCase):
    def venue(self, cash, lots=1):
        w = SessionLedger({1: 100*SCALE, 2: 50*SCALE})
        for who, atoms in (("trader", cash), ("maker", 5000), ("backer", 500)):
            w.apply("deposit", who, atoms)
        w.apply("configure_exposure_budget", 1, 10, 0)
        w.apply("commit_backstop", "backer", "backer", "receiver", 1, 500, 10, 1, 50)
        w.apply("fill", "trader", "maker", 1, lots, 100*SCALE, 2)
        return w

    def refuses(self, w, message, *action):
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, message):
            w.apply(*action)
        self.assertEqual(w.__dict__, before)

    def test_rebound_releases_force_even_though_admission_still_fails(self):
        w = self.venue(20)
        w.apply("fill", "trader", "maker", 2, 1, 50*SCALE, 2)
        w.apply("mark", 2, 39*SCALE, 0)
        w.apply("fill", "trader", "maker", 2, -1, 39*SCALE, 2)
        w.apply("collect", "trader")
        self.assertEqual(w.accounts["trader"].cash, 6)
        w.apply("mark", 1, 98*SCALE, 0)
        self.assertEqual(w.health("trader")[1], -9*SCALE//10)
        w.apply("begin_cross", "trader", 1, 0)
        self.refuses(w, "session lock", "withdraw", "trader", 1)
        w.apply("mark", 1, 102*SCALE, 0)
        self.assertEqual(w.health("trader")[1], 29*SCALE//10)
        self.refuses(w, "no further", "take_cross", "trader", 1, 0, 1, 10, "receiver")
        w.apply("finish_cross", "trader", 1, 0)
        self.assertEqual(w.accounts["trader"].legs[1].lots, 1)
        self.assertEqual(w.withdrawable("trader"), 0)

    def test_duplicate_chunk_and_oversized_request_cannot_take_recovered_exposure(self):
        w = self.venue(101, lots=10)
        w.apply("mark", 1, 94*SCALE, 0)
        self.assertEqual(w.health("trader")[1], -7*SCALE)
        w.apply("begin_cross", "trader", 1, 0)
        w.apply("take_cross", "trader", 1, 0, 1, 1, "receiver")
        saved = deepcopy(w)
        self.refuses(w, "stale session", "take_cross", "trader", 1, 0, 1, 10, "receiver")
        saved.apply("take_cross", "trader", 1, 1, 1, 10, "receiver")
        self.assertEqual(saved.accounts["trader"].legs[1].lots, 8)
        self.assertEqual(saved.accounts["receiver"].legs[1].lots, 2)
        self.assertGreater(saved.health("trader")[1], 0)
        saved.apply("finish_cross", "trader", 1, 2)
        saved.audit()

    def test_two_market_loss_uses_shared_cash_once_and_keeps_unresolved_account_locked(self):
        w = SessionLedger({1:100*SCALE, 2:100*SCALE, 3:100*SCALE})
        for who, atoms in (("trader",62),("maker",1000),("backer",100)):
            w.apply("deposit",who,atoms)
        for mid in (1,2,3):
            claimant, peer = "claimant"+str(mid), "peer"+str(mid)
            w.apply("deposit",claimant,100)
            w.apply("deposit",peer,100)
            w.apply("fill",claimant,peer,mid,1,100*SCALE,0)
            w.apply("mark",mid,105*SCALE,0)
            w.apply("fill",claimant,peer,mid,-1,105*SCALE,0)
            w.apply("collect",peer)
            w.apply("mark",mid,100*SCALE,0)
        for mid in (1,2):
            w.apply("configure_exposure_budget",mid,1,0)
            w.apply("commit_backstop","backer","backer","r"+str(mid),mid,50,1,0,30)
            w.apply("fill","trader","maker",mid,1,100*SCALE,2)
        for mid in (1,2):
            w.apply("mark",mid,50*SCALE,0)
        self.refuses(w, "verified cross deficit", "collect", "trader")
        w.apply("begin_cross","trader",1,0)
        self.assertEqual(w.debtor_markets["trader"],{1,2})
        for mid in (1,2):
            self.refuses(w,"default gate","pay","claimant"+str(mid),mid,1,1)
        w.apply("pay","claimant3",3,1,1)
        w.apply("withdraw","claimant3",1)
        self.refuses(w,"invalid selected","take_cross","trader",1,0,2,1,"r2")
        w.apply("take_cross","trader",1,0,1,1,"r1")
        self.refuses(w,"eligible funded receiver","take_cross","trader",1,1,2,1,"r1")
        w.apply("take_cross","trader",1,1,2,1,"r2")
        # The five atoms already in each pool belong to earlier settled losses.
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, "default gate"):
            w.apply_atomic([("collect_cross","trader",1,2,1),("pay","claimant2",2,1,1)])
        self.assertEqual(w.__dict__, before)
        w.apply("collect_cross","trader",1,2,1)
        self.assertEqual([w.markets[m].pool for m in (1,2)],[55,15])
        self.assertEqual(w.debtor_markets["trader"], {2})
        w.apply("pay","claimant1",1,1,1)
        self.refuses(w,"default gate","pay","claimant2",2,1,1)
        self.assertEqual([w.accounts["trader"].legs[m].trading for m in (1,2)],[0,-40*SCALE])
        self.assertEqual(w.accounts["trader"].cash,0)
        self.refuses(w,"unresolved flat debt","finish_cross","trader",1,3)
        w.apply("deposit","trader",40)
        w.apply("collect_cross","trader",1,3,2)
        w.apply("finish_cross","trader",1,4)
        self.assertEqual([w.markets[m].pool for m in (1,2)],[54,55])
        self.assertFalse(w.market_restricted(2))
        w.audit()

    def test_overlap_and_safe_reduction_preserve_the_other_default(self):
        w = SessionLedger({1:100*SCALE, 2:100*SCALE})
        w.apply("deposit","maker",1000)
        w.apply("create_isolated","isolated",1)
        for who in ("first","second","isolated"):
            w.apply("deposit",who,11)
            w.apply("fill",who,"maker",1,1,100*SCALE,2)
        w.apply("mark",1,80*SCALE,0)
        w.apply("begin_cross","first",1,0)
        w.apply("begin_cross","second",1,0)
        self.refuses(w, "liquidation session lock","fill","first","maker",1,1,80*SCALE,0)
        w.apply("fill","first","maker",1,-1,80*SCALE,0)
        self.assertEqual(w.accounts["first"].legs[1].lots,0)
        w.apply("deposit","first",10)
        w.apply("collect_cross","first",1,0,1)
        w.apply("finish_cross","first",1,1)
        self.assertEqual(w.debtor_markets["second"],{1})
        self.assertTrue(w.market_restricted(1))
        w.apply("record_default","isolated",1)
        w.apply("deposit","second",10)
        w.apply("collect_cross","second",1,0,1)
        self.assertEqual(w.debtor_markets["second"],set())
        self.assertTrue(w.market_restricted(1))
        self.assertFalse(w.market_restricted(2))
        w.audit()

    def test_flat_cross_debts_share_one_backing_atom(self):
        w = SessionLedger({1: SCALE, 2: SCALE})
        for who in ("trader", "maker"):
            w.apply("deposit", who, 1 if who == "trader" else 3)
        for mid in (1, 2):
            w.apply("fill", "trader", "maker", mid, 1, SCALE, 0)
        for mid, loss in [(1, 4*SCALE//10), (2, SCALE//2)]:
            w.apply("mark", mid, SCALE-loss, 0)
            w.apply("fill", "trader", "maker", mid, -1, SCALE-loss, 0)
        withdraw = deepcopy(w)
        withdraw.apply("deposit", "trader", 2)
        withdraw.apply("withdraw", "trader", 2)
        w.apply("collect", "trader")
        for state, cash in [(withdraw, 0), (w, 0)]:
            self.assertEqual(state.accounts["trader"].cash, cash)
            self.assertEqual([state.markets[m].pool_fraction for m in (1,2)], [4*SCALE//10, SCALE//2])
            self.assertEqual([state.markets[m].dust for m in (1,2)], [0, SCALE//10])
            self.assertFalse(state.debts("trader"))
            state.audit()
