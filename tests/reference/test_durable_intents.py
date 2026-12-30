"""Independent durable orders. Financial execution delegates to the rational ledger's actual fill."""
from copy import deepcopy
from fractions import Fraction
from math import ceil
import struct
import unittest

from owner import delegate

from ledger import BPS, SCALE, Ledger, Leg, Rejected, require


class IntentLedger(Ledger):
    isolated_limit = 16  # Individual order control.

    def __init__(self, markets):
        super().__init__(markets)
        self.orders = {}
        self.generations = {}
        # F028. Scope the independent model to direct live cancellations.
        self.cancellation_grants = {}

    def read_grant(self, owner, margin):
        # The fixture supplies a committed trader margin. Other permissions have
        # no bearing on direct cancellation, including ordinary payment.
        key, expiry, flags = struct.unpack_from("<32sqB", margin, 109)
        self.cancellation_grants.pop(owner, None)
        if flags in {2, 3, 6, 7}:
            self.cancellation_grants[owner] = key, expiry

    def audit(self):
        super().audit()
        for owner, account in self.accounts.items():
            total = sum(o["held"] for (name,_),o in self.orders.items() if name == owner)
            require(account.reserved == total, "unmatched funded reservation")

    def _apply(self, op, args):
        if op == "fill":
            left, right, mid, *_ = args
            old = {name:self.accounts[name].legs.get(mid, Leg()).lots for name in (left,right)}
            super()._apply(op,args)
            for name,lots in old.items():
                if lots and lots*self.accounts[name].legs[mid].lots <= 0:
                    self.generations[name,mid] = self.generations.get((name,mid),1)+1
            return
        if op not in ("place_order", "cancel_order", "expire_order", "fill_order", "replace_order"):
            return super()._apply(op,args)
        signer,owner,number,*terms = args
        key = owner,number
        a = self.accounts[owner]
        if op != "place_order":
            require(key in self.orders, "unknown order")
        if op == "replace_order":
            old = self.orders[key]
            revision, *new_terms = terms
            require(old["open"] and old["rev"] == revision and old["mid"] == new_terms[0]
                    and old["generation"] == new_terms[4], "stale replacement")
            self._apply("cancel_order", (signer, owner, number, revision))
            del self.orders[key]
            self._apply("place_order", (signer, owner, number, *new_terms))
            self.orders[key]["rev"] = revision + 1
            return
        if op == "place_order":
            require(len(terms) == 10, "signed all-in bound required")
            mid,qty,limit,fee,generation,expiry,reduce,trigger,partial,all_in = terms
            require(type(all_in) is int and all_in >= 0, "invalid signed all-in bound")
            require(signer==owner and key not in self.orders and qty and limit>0 and fee>0 and
                    expiry>self.time and generation==self.generations.get((owner,mid),1),"invalid order")
            if a.isolated_market is not None:
                live = sum(key[0] == owner and order["mid"] == mid and order["open"]
                           for key, order in self.orders.items())
                require(live < self.isolated_limit, "isolated live-order cap")
            m = self.markets[mid]
            old = a.legs.get(mid,Leg())
            require(not reduce or (old.lots*qty<0 and abs(qty)<=abs(old.lots)), "order could increase exposure")
            require(reduce or not any(self.market_restricted(market) for market in {*a.legs,mid}),
                    "restricted portfolio")
            preview = deepcopy(self)
            preview.accounts[owner].legs.setdefault(mid,Leg()).fill(qty,limit,m.index)
            _,_,prior,im = self.health(owner)
            _,_,after,new_im = preview.health(owner)
            lock = max(0,ceil(new_im/SCALE)-ceil(im/SCALE)) + ceil(max(0,prior-after)/SCALE) + fee
            require(a.cash-a.reserved>=lock,"insufficient unreserved cash")
            require(reduce or prior-lock*SCALE>=ceil(im/SCALE)*SCALE,"placement below initial margin")
            a.reserved += lock
            self.orders[key] = dict(mid=mid,qty=qty,limit=limit,fee=fee,held=lock,generation=generation,
                                    rev=1,expiry=expiry,reduce=reduce,trigger=trigger,open=True,
                                    partial=partial, placed=abs(qty), risk=lock-fee, all_in=all_in)
            return
        o = self.orders[key]
        rev,*terms = terms
        require(o["open"] and rev==o["rev"],"stale order")
        if op=="cancel_order":
            if signer != owner:
                grant = self.cancellation_grants.get(owner)
                require(grant is not None and signer == grant[0] and self.time < grant[1],
                        "owner required without a current cancellation grant")
        elif op=="expire_order":
            require(self.time>=o["expiry"],"live order")
        else:
            peer,price,*requested = terms
            m = self.markets[o["mid"]]
            lots = requested[0] if requested else abs(o["qty"])
            require(0 < lots <= abs(o["qty"]) and (o["partial"] or lots == abs(o["qty"])), "unsigned partial")
            qty = lots if o["qty"] > 0 else -lots
            fee = ceil(Fraction(lots * price * 2, BPS * SCALE))
            require(self.time<o["expiry"] and self.generations.get((owner,o["mid"]),1)==o["generation"],"stale order")
            gate=o["trigger"]
            require(gate is None or (m.price>=gate[1] if gate[0]=="above" else m.price<=gate[1]),"trigger not reached")
            require((price<=o["limit"] if qty>0 else price>=o["limit"]) and
                    fee<=o["fee"],"outside signed economics")
            gross = Fraction(lots * price, SCALE)
            rate = Fraction(o["all_in"], o["placed"])
            net = gross + fee if qty > 0 else gross - fee
            require(net / lots <= rate if qty > 0 else net / lots >= rate, "partial all-in rate")
            old=a.legs.get(o["mid"],Leg()).lots
            require(not o["reduce"] or (old*qty<0 and abs(qty)<=abs(old)),"reduce-only")
        a.reserved -= o["held"]
        o.update(rev=rev + 1, held=0, open=False)
        if op == "fill_order":
            o["qty"] -= qty
            o["fee"] -= fee
            if o["qty"]:
                remaining_share = Fraction(abs(o["qty"]), o["placed"])
                o.update(open=True, held=ceil(o["risk"] * remaining_share) + o["fee"])
                a.reserved += o["held"]
            self._apply("fill", (owner, peer, o["mid"], qty, price, 2))


class UnifiedIntentLedger(IntentLedger):
    """Financial projection only. Storage checks belong to the signed bank."""
    isolated_limit = 32


class DurableOrders(unittest.TestCase):
    def book(self):
        w=IntentLedger({1:100*SCALE,2:110*SCALE})
        for name,cash in (("trader",40),("maker",1000)):
            w.apply("deposit",name,cash)
        return w

    def refuses(self,w,message,*action):
        prior=deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected,message):
            w.apply(*action)
        self.assertEqual(w.__dict__,prior)

    def test_isolated_capacity_counts_open_orders_and_releases_one_slot(self):
        w = IntentLedger({1: 100*SCALE})
        for owner in ("isolated", "cross"):
            if owner == "isolated":
                w.apply("create_isolated", owner, 1)
            w.apply("deposit", owner, 1000)
            terms = (1, 1, 100*SCALE, 1, 1, 1000, False, None, True, 101)
            for n in range(16):
                w.apply("place_order", owner, owner, n, *terms)
            if owner == "isolated":
                self.refuses(w, "live-order cap", "place_order", owner, owner, 16, *terms)
                w.apply("replace_order", owner, owner, 0, 1, *terms)
                self.assertEqual(w.orders[owner, 0]["rev"], 2)
                w.apply("cancel_order", owner, owner, 0, 2)
            w.apply("place_order", owner, owner, 16, *terms)
            self.assertEqual(sum(key[0] == owner and order["open"] for key, order in w.orders.items()),
                             16 if owner == "isolated" else 17)

    def test_unified_capacity_preserves_siblings_and_cash(self):
        w = UnifiedIntentLedger({1: 100*SCALE})
        owner = "isolated"
        w.apply("create_isolated", owner, 1)
        w.apply("deposit", owner, 1000)
        terms = (1, 1, 100*SCALE, 1, 1, 1000, False, None, True, 101)
        keys = [((i + 1) << 6) | i for i in range(32)]
        for key in keys:
            w.apply("place_order", owner, owner, key, *terms)
        self.assertEqual(w.accounts[owner].reserved, 32 * 11)
        # The ledger counts obligations. Reusing a physical row also
        # requires the page and sequence checks of the storage contract.
        self.refuses(w, "live-order cap", "place_order", owner, owner, 33 << 6, *terms)
        target = keys[16]
        siblings = {k: deepcopy(v) for k, v in w.orders.items() if k != (owner, target)}
        larger = (1, 2, 100*SCALE, 2, 1, 1000, False, None, True, 202)
        w.apply("replace_order", owner, owner, target, 1, *larger)
        self.assertEqual(w.accounts[owner].reserved, 31 * 11 + 22)
        self.refuses(w, "stale order", "cancel_order", owner, owner, target, 1)
        w.apply("cancel_order", owner, owner, target, 2)
        self.assertEqual(w.accounts[owner].reserved, 31 * 11)
        self.refuses(w, "stale order", "cancel_order", owner, owner, target, 2)
        w.apply("place_order", owner, owner, (35 << 6) | 16, *terms)
        self.assertEqual(w.accounts[owner].reserved, 32 * 11)
        self.assertEqual(w.accounts[owner].cash, 1000)
        self.assertEqual({k: w.orders[k] for k in siblings}, siblings)
        w.audit()

    def live_order(self):
        w = self.book()
        w.apply("fill", "trader", "maker", 1, 1, 100*SCALE, 2)
        w.apply("place_order", "trader", "trader", 1,
                1, -1, 100*SCALE, 1, 1, 1000, True, None, False, 99)
        return w

    def test_live_cancel_releases_one_atom_without_moving_cash(self):
        w = self.live_order()

        def balances():
            a = w.accounts["trader"]
            return a.cash, a.reserved, a.legs[1].lots, w.health("trader")[2]

        self.assertEqual(balances(), (39, 1, 1, 38*SCALE))
        self.assertGreater(w.health("trader")[1], 0)
        self.refuses(w, "live order", "expire_order", "keeper", "trader", 1, 1)
        w.apply("cancel_order", "trader", "trader", 1, 1)
        self.assertEqual(balances(), (39, 0, 1, 39*SCALE))
        self.refuses(w, "stale order", "cancel_order", "trader", "trader", 1, 1)
        w.audit()

    def test_direct_cancel_reads_current_grant(self):
        signer, other = bytes([11])*32, bytes([12])*32
        for mask in range(8):
            with self.subTest(mask=mask):
                w = self.live_order()
                margin = bytearray(1698)
                # Begin with an active grant so mask zero tests revocation.
                delegate(margin, struct.pack("<32sqB", signer, w.time+5, 2), w.time)
                w.read_grant("trader", margin)
                payload = struct.pack("<32sqB", signer, w.time+2, mask) if mask else bytes(41)
                delegate(margin, payload, w.time)
                w.read_grant("trader", margin)
                self.refuses(w, "current cancellation", "cancel_order", other, "trader", 1, 1)
                if mask & 2:
                    w.apply("cancel_order", signer, "trader", 1, 1)
                    self.refuses(w, "stale order", "cancel_order", signer, "trader", 1, 1)
                else:
                    self.refuses(w, "current cancellation", "cancel_order", signer, "trader", 1, 1)
                    self.assertEqual(w.accounts["trader"].reserved, 1)
                    w.apply("cancel_order", "trader", "trader", 1, 1)
                a = w.accounts["trader"]
                self.assertEqual((a.cash, a.reserved, a.legs[1].lots), (39, 0, 1))

    def test_cancel_grant_replacement_and_exact_expiry(self):
        w = self.live_order()
        margin = bytearray(1698)
        first, second = bytes([11])*32, bytes([12])*32
        for signer in (first, second):
            delegate(margin, struct.pack("<32sqB", signer, w.time+2, 2), w.time)
            w.read_grant("trader", margin)
        self.refuses(w, "current cancellation", "cancel_order", first, "trader", 1, 1)
        # A cancellation grant confers no placement permission.
        self.refuses(w, "invalid order", "place_order", second, "trader", 2,
                     1, -1, 100*SCALE, 1, 1, 1000, True, None, False, 99)
        w.apply("advance_clock", 2)
        self.refuses(w, "current cancellation", "cancel_order", second, "trader", 1, 1)
        self.assertEqual(w.accounts["trader"].reserved, 1)
        w.apply("advance_clock", 1000)
        w.apply("expire_order", "keeper", "trader", 1, 1)
        self.assertEqual(w.accounts["trader"].reserved, 0)

    def test_every_chunk_protects_the_signed_rate(self):
        for qty, signed_total, acceptable in ((2,201,99),(-2,199,101)):
            with self.subTest(qty=qty):
                w=self.book()
                w.apply("place_order","trader","trader",1,1,qty,100*SCALE,2,1,1000,False,None,True,signed_total)
                self.refuses(w,"partial all-in rate","fill_order","keeper","trader",1,1,"maker",100*SCALE,1)
                w.apply("fill_order","keeper","trader",1,1,"maker",acceptable*SCALE,1)
                self.assertEqual((w.orders["trader",1]["fee"],w.accounts["trader"].reserved),(1,11))
                self.refuses(w,"partial all-in rate","fill_order","keeper","trader",1,2,"maker",100*SCALE,1)

    def test_later_admission_and_exclusive_order_funds(self):
        w=self.book()
        w.apply("place_order","trader","trader",1,1,1,100*SCALE,1,1,1000,False,None,False,101)
        w.apply("place_order","trader","trader",2,2,1,110*SCALE,1,1,1000,False,None,False,111)
        self.assertEqual(w.accounts["trader"].reserved,23)
        w.apply("mark",1,80*SCALE,0)
        self.refuses(w,"post-fill admission","fill_order","keeper","trader",1,1,"maker",100*SCALE)
        self.assertEqual(w.orders["trader",1]["held"],11)
        w.apply("deposit","trader",1)
        w.apply("fill_order","keeper","trader",1,1,"maker",100*SCALE)
        a=w.accounts["trader"]
        self.assertEqual((a.cash,a.reserved,a.legs[1].claim(w.markets[1])),(40,12,-20*SCALE))
        self.assertEqual(w.health("trader")[2],8*SCALE)
        self.refuses(w,"stale order","cancel_order","trader","trader",1,2)
        self.refuses(w,"owner required","cancel_order","keeper","trader",2,1)
        w.apply("cancel_order","trader","trader",2,1)
        self.assertEqual(w.accounts["trader"].reserved,0)

    def test_stop_expiry_and_reopened_exposure(self):
        w=self.book()
        w.apply("fill","trader","maker",1,1,100*SCALE,2)
        w.apply("place_order","trader","trader",1,1,-1,90*SCALE,1,1,1000,True,("below",95*SCALE),False,89)
        self.refuses(w,"trigger not reached","fill_order","keeper","trader",1,1,"maker",94*SCALE)
        w.apply("fill","trader","maker",1,-1,100*SCALE,2)
        w.apply("fill","trader","maker",1,1,100*SCALE,2)
        w.apply("mark",1,94*SCALE,0)
        self.refuses(w,"stale order","fill_order","keeper","trader",1,1,"maker",94*SCALE)
        w.apply("advance_clock",1000)
        w.apply("expire_order","keeper","trader",1,1)
        self.assertEqual(w.accounts["trader"].legs[1].lots,1)
        self.refuses(w,"stale order","expire_order","keeper","trader",1,1)

    def test_partial_then_later_fill_keeps_sibling_cash_and_current_admission(self):
        w = self.book()
        w.apply("deposit", "trader", 12)
        w.apply("place_order", "trader", "trader", 1, 1, 2, 100*SCALE, 2, 1, 1000, False, None, True, 202)
        w.apply("place_order", "trader", "trader", 2, 2, 1, 110*SCALE, 1, 1, 1000, False, None, False, 111)
        w.apply("mark", 1, 80*SCALE, 0)
        w.apply("fill_order", "keeper", "trader", 1, 1, "maker", 100*SCALE, 1)
        o = w.orders["trader", 1]
        self.assertEqual((o["qty"], o["held"], o["fee"], w.accounts["trader"].reserved), (1, 11, 1, 23))
        self.refuses(w, "stale order", "cancel_order", "trader", "trader", 1, 1)
        self.refuses(w, "post-fill admission", "fill_order", "keeper", "trader", 1, 2, "maker", 100*SCALE)
        w.apply("deposit", "trader", 18)
        w.apply("fill_order", "keeper", "trader", 1, 2, "maker", 100*SCALE)
        self.assertEqual((w.orders["trader", 1]["open"], w.accounts["trader"].reserved), (False, 12))
        self.assertEqual(w.accounts["trader"].legs[1].lots, 2)

    def test_replace_races_and_rollback(self):
        w = self.book()
        terms = (1, 2, 100*SCALE, 2, 1, 1000, False, None, False, 202)
        w.apply("place_order", "trader", "trader", 1, *terms)
        self.refuses(w, "unsigned partial", "fill_order", "keeper", "trader", 1, 1, "maker", 100*SCALE, 1)
        self.refuses(w, "insufficient unreserved cash", "replace_order", "trader", "trader", 1, 1,
                     1, 8, 100*SCALE, 2, 1, 1000, False, None, False, 802)
        w.apply("replace_order", "trader", "trader", 1, 1, 1, 1, 100*SCALE, 1, 1, 1000, False, None, False, 101)
        self.assertEqual(w.accounts["trader"].reserved, 11)
        self.refuses(w, "stale order", "fill_order", "keeper", "trader", 1, 1, "maker", 100*SCALE)
        w.apply("cancel_order", "trader", "trader", 1, 2)
        self.refuses(w, "stale order", "fill_order", "keeper", "trader", 1, 2, "maker", 100*SCALE)
