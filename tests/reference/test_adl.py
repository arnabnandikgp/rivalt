"""Independent exact-notional vector for a guardian-authorized full isolated pair.

The scenario covers financial eligibility and accounting after authorization.
Emergency authorization, capacity evidence and on-chain settlement are P09 gates.
"""
from copy import deepcopy
from fractions import Fraction
from pathlib import Path
from random import Random
import subprocess
import unittest

from ledger import Rejected, SCALE, require
from test_durable_intents import IntentLedger


class AuthorizedPairLedger(IntentLedger):
    def _apply(self, op, args):
        if op != "authorized_full_pair":
            return super()._apply(op, args)
        mid, victim, opposite, *witnesses = args
        market = self.markets[mid]
        source, winner = self.accounts[victim], self.accounts[opposite]
        require(victim != opposite and source.isolated_market == winner.isolated_market == mid,
                "isolated pair required")
        require(market.restricted and any(m == mid and epoch == market.default_epoch and debtor == victim
                    for _, m, epoch, _, debtor, _ in self.default_evidence), "verified pending source required")
        left, right = source.legs[mid], winner.legs[mid]
        require(left.lots and left.lots == -right.lots, "full opposite exposure required")
        funded = source.cash * SCALE + self.lane_fractions.get(victim, 0)
        equity = self.health(victim)[0]
        require(equity < 0 and right.open_pnl(market.price) >= -equity and right.claim(market) >= -equity, "bankrupt source and sufficient opposing profit")
        price = market.price - Fraction(equity, left.lots)
        quantity = abs(left.lots)
        notional = quantity * price
        require(1 <= price <= 10**15 and notional.denominator == 1, "unsupported notional")
        live = {key for key, order in self.orders.items()
                if key[0] in (victim, opposite) and order["open"] and order["mid"] == mid}
        require(len(witnesses) == len(live) and set(witnesses) == live, "incomplete or unrelated orders")
        for key in live:
            order = self.orders[key]
            if key[0] == victim or order["generation"] == self.generations.get((opposite, mid), 1):
                self.accounts[key[0]].reserved -= order["held"]
                order.update(open=False, held=0, rev=order["rev"]+1)
        for who in (victim, opposite):
            self.generations[who, mid] = self.generations.get((who, mid), 1) + 1
        for leg in (left, right):
            leg.fill(-leg.lots, price, market.index)
            leg.net_realized()
        require(left.claim(market) == -funded and self.health(opposite)[1] >= 0, "post-close equity")
        self._collect(victim, recognize_open=False)
        require(left.claim(market) == 0 and source.cash == 0 and not self.lane_fractions.get(victim),
                "full collection of the distressed position only")
        self.adl_event = dict(aggregate_notional=int(notional), closed_lots=quantity)


class FullPairNotional(unittest.TestCase):
    def world(self, side):
        w = AuthorizedPairLedger({1: 100*SCALE})
        w.markets[1].im, w.markets[1].mm = 30, 15
        for name, balance in (("distressed", 2), ("winner", 30)):
            w.apply("create_isolated", name, 1)
            w.apply("deposit", name, balance)
        w.apply("fill", "distressed", "winner", 1, 3*side, 100*SCALE, 2)
        return w

    def test_exact_full_pair_in_both_directions(self):
        for side in (1, -1):
            w = self.world(side)
            before = deepcopy(w.__dict__)
            with self.assertRaises(Rejected):
                w.apply("authorized_full_pair", 1, "distressed", "winner")
            self.assertEqual(before, w.__dict__)
            w.apply("mark", 1, (100-side)*SCALE, 0)
            self.assertEqual(w.health("distressed")[0], -2*SCALE)
            aggregate = (300-side)*SCALE
            before = deepcopy(w.__dict__)
            with self.assertRaises(Rejected):
                w.apply("fill", "distressed", "winner", 1, -3*side, Fraction(aggregate, 3), 2)
            self.assertEqual(before, w.__dict__)
            w.apply("record_default", "distressed", 1)
            w.apply("authorized_full_pair", 1, "distressed", "winner")
            self.assertEqual(w.adl_event, dict(aggregate_notional=aggregate, closed_lots=3))
            self.assertEqual(w.accounts["distressed"].cash, 0)
            self.assertEqual(w.accounts["winner"].cash, 30)
            self.assertEqual(w.accounts["winner"].legs[1].trading, SCALE)
            self.assertEqual(w.totals()[1], (0, SCALE, SCALE, 0))
            self.assertEqual((w.vault, w.markets[1].fees, w.markets[1].insurance_vault), (32, 1, 0))
            with self.assertRaises(Rejected):
                w.apply("authorized_full_pair", 1, "distressed", "winner")

    def test_adl_cancels_only_the_retired_exposure_atomically(self):
        w = self.world(1)
        w.apply("create_isolated", "sibling", 1)
        w.apply("deposit", "sibling", 30)
        for owner, number, reduce in (("winner", 1, True), ("winner", 2, True), ("sibling", 1, False)):
            w.apply("place_order", owner, owner, number, 1, 1, 99*SCALE, 1, 1, 1000, reduce, None, False, 100)
        w.apply("mark", 1, 99*SCALE, 0)
        w.apply("record_default", "distressed", 1)
        witnesses = (("winner", 1), ("winner", 2))
        call = ("authorized_full_pair", 1, "distressed", "winner")
        before = deepcopy(w.__dict__)
        for actions in ([call+witnesses[:1]], [call+witnesses+(("sibling", 1),)],
                        [call+witnesses+witnesses[:1]], [call+witnesses, call+witnesses],
                        [("cancel_order", "keeper", "winner", 1, 1)]):
            with self.assertRaises(Rejected):
                w.apply_atomic(actions)
            self.assertEqual(w.__dict__, before)
        w.apply(*call, *witnesses)
        self.assertEqual(w.accounts["winner"].reserved, 0)
        self.assertEqual([w.orders[k]["rev"] for k in witnesses], [2, 2])
        self.assertEqual(w.orders["sibling", 1], before["orders"]["sibling", 1])
        self.assertEqual(w.accounts["sibling"].reserved, before["accounts"]["sibling"].reserved)
        self.assertEqual(w.accounts["winner"].legs[1].trading, SCALE)

    def test_earlier_generation_reservations_stay_with_the_healthy_account(self):
        w = AuthorizedPairLedger({1: 100*SCALE})
        w.markets[1].im, w.markets[1].mm = 30, 15
        for owner in ("debtor", "winner"):
            w.apply("create_isolated", owner, 1)
            w.apply("deposit", owner, 25)
        w.apply("fill", "debtor", "winner", 1, 1, 100*SCALE, 2)
        for owner, direction in (("debtor", -1), ("winner", 1)):
            w.apply("place_order", owner, owner, 1, 1, direction, 100*SCALE, 1, 1, 1000, True, None, False, 100+direction)
        w.apply("fill", "debtor", "winner", 1, -1, 100*SCALE, 2)
        w.apply("fill", "debtor", "winner", 1, 1, 100*SCALE, 2)
        w.apply("place_order", "winner", "winner", 2, 1, 1, 100*SCALE, 1, 2, 1000, True, None, False, 101)
        w.apply("mark", 1, 75*SCALE, 0)
        w.apply("record_default", "debtor", 1)
        earlier = deepcopy(w.orders["winner", 1])
        w.apply("authorized_full_pair", 1, "debtor", "winner", ("debtor",1), ("winner",1), ("winner",2))
        self.assertEqual(w.orders["winner",1], earlier)
        self.assertEqual(w.accounts["winner"].reserved, earlier["held"])
        self.assertFalse(w.orders["debtor",1]["open"])
        self.assertFalse(w.orders["winner",2]["open"])
        self.assertEqual(w.accounts["debtor"].reserved, 0)

    def test_both_full_order_books_settle_or_roll_back_together(self):
        w = AuthorizedPairLedger({1: 100*SCALE})
        w.markets[1].im, w.markets[1].mm = 30, 15
        for name in ("debtor", "winner"):
            w.apply("create_isolated", name, 1)
            w.apply("deposit", name, 41)
        w.apply("fill", "debtor", "winner", 1, 1, 100*SCALE, 2)
        keys = []
        for owner, side in (("debtor", -1), ("winner", 1)):
            for n in range(1, 18):
                trigger = (None, ("above", 105*SCALE), ("below", 95*SCALE))[n % 3]
                place = ("place_order", owner, owner, n, 1, side, 100*SCALE, 1, 1, 1000, True, trigger, False, 100+side)
                if n <= 16:
                    w.apply(*place)
                    keys.append((owner, n))
                else:
                    self.assertGreater(w.accounts[owner].cash - w.accounts[owner].reserved, 1)
                    before = deepcopy(w.__dict__)
                    with self.assertRaisesRegex(Rejected, "isolated live-order cap"):
                        w.apply(*place)
                    self.assertEqual(w.__dict__, before)
        w.apply("mark", 1, 59*SCALE, 0)
        w.apply("record_default", "debtor", 1)
        pair = ("authorized_full_pair", 1, "debtor", "winner", *keys)
        before = deepcopy(w.__dict__)
        for actions in ([pair[:-1]], [pair, pair]):
            with self.assertRaises(Rejected):
                w.apply_atomic(actions)
            self.assertEqual(w.__dict__, before)
        w.apply(*pair)
        self.assertTrue(all(not w.orders[k]["open"] and w.orders[k]["rev"] == 2 for k in keys))
        self.assertEqual([w.accounts[n].reserved for n in ("debtor", "winner")], [0, 0])
        self.assertEqual(w.accounts["winner"].legs[1].trading, 40*SCALE)

    def test_full_pair_against_rational_close_prices(self):
        manifest = Path(__file__).resolve().parents[2] / "crates/financial-core/Cargo.toml"
        for quantum in (1, 10**6):
            rng = Random(91013)
            rows, expected = [], []
            for _ in range(1024):
                atom = SCALE * quantum
                q = rng.choice((-1, 1)) * rng.randint(1, 15)
                r = -q if rng.randrange(5) else -2*q
                mark = rng.randint(90, 110) * atom
                index = rng.randint(-100, 100)
                left_entry = Fraction(rng.randrange(92*SCALE, 108*SCALE) * quantum, 1)
                right_entry = Fraction(rng.randrange(92*SCALE, 108*SCALE) * quantum, 1)
                left_checkpoint, right_checkpoint = rng.randint(-200, 200), rng.randint(-200, 200)
                trading, funding = rng.randrange(-atom, atom), rng.randrange(-atom, atom)
                right_trading, right_funding = rng.randrange(-3*atom, 3*atom), rng.randrange(-atom, atom)
                funded, pool = rng.randrange(8*atom), rng.randrange(4*atom)
                rows.append("adl-full " + " ".join(map(str, [
                    q, int(q*left_entry), q*left_checkpoint, trading, funding,
                    r, int(r*right_entry), r*right_checkpoint, right_trading, right_funding,
                    funded, pool, mark, index])))
                left_funding = funding + q*(left_checkpoint-index)
                right_due = right_funding + r*(right_checkpoint-index)
                equity = funded + trading + left_funding + q*(mark-left_entry)
                sacrifice = -equity
                profit = right_trading + right_due + r*(mark-right_entry)
                clearing_price = left_entry - Fraction(funded+trading+left_funding, q)
                if r != -q or sacrifice <= 0 or r*(mark-right_entry) < sacrifice or profit < sacrifice or not quantum <= clearing_price <= 10**15*quantum:
                    expected.append("reject")
                    continue
                remaining_trade = right_trading + r*(clearing_price-right_entry)
                if remaining_trade * right_due < 0:
                    netted = min(abs(remaining_trade), abs(right_due)) * (1 if remaining_trade > 0 else -1)
                    remaining_trade -= netted
                    right_due += netted
                self.assertEqual(remaining_trade+right_due, profit-sacrifice)
                expected.append(" ".join(map(str, map(int, [
                    abs(q), abs(q)*clearing_price, sacrifice, remaining_trade, right_due, pool+funded, funded, funded, 0]))))
            accepted = len(rows)-expected.count("reject")
            self.assertGreater(accepted, 50)
            self.assertGreater(expected.count("reject"), 100)
            cmd = ["cargo", "run", "--quiet", "--locked", "--offline", "--manifest-path", str(manifest), "--example", "oracle_compare"]
            if quantum > 1:
                cmd += ["--features", "exact-lane-cash"]
            result = subprocess.run(cmd, input="\n".join(rows)+"\n", text=True, capture_output=True, check=True)
            actual = result.stdout.splitlines()
            self.assertEqual(len(actual), len(expected))
            for row, outcome, want in zip(rows, actual, expected):
                self.assertEqual("reject" if outcome.startswith("reject ") else outcome, want, row)

    def test_realized_claim_from_completed_trade_survives_ineligible_and_boundary_closes(self):
        for entry in (98, 99):
            w = AuthorizedPairLedger({1: 100*SCALE})
            w.markets[1].im, w.markets[1].mm = 30, 15
            for name, balance in (("debtor",2), ("opposite",20), ("relay",40), ("early",40)):
                w.apply("create_isolated", name, 1)
                w.apply("deposit", name, balance)
            w.apply("fill", "debtor", "relay", 1, 1, 100*SCALE, 2)
            w.apply("fill", "early", "opposite", 1, 1, 100*SCALE, 2)
            w.apply("mark", 1, 98*SCALE, 0)
            w.apply("fill", "early", "opposite", 1, -1, 98*SCALE, 2)
            w.apply("fill", "relay", "opposite", 1, 1, entry*SCALE, 2)
            w.apply("record_default", "debtor", 1)
            self.assertEqual(w.accounts["opposite"].legs[1].trading, 2*SCALE)
            if entry == 98:
                before = deepcopy(w.__dict__)
                with self.assertRaises(Rejected):
                    w.apply("authorized_full_pair", 1, "debtor", "opposite")
                self.assertEqual(w.__dict__, before)
                self.assertEqual(w.health("debtor")[0], -SCALE)
                self.assertTrue(w.markets[1].restricted)
            else:
                w.apply("authorized_full_pair", 1, "debtor", "opposite")
                self.assertEqual(w.accounts["opposite"].legs[1].lots, 0)
                self.assertEqual(w.accounts["opposite"].legs[1].trading, 2*SCALE)
                self.assertEqual(w.markets[1].pool, 1)
