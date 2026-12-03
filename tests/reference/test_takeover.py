"""Independent isolated backstop scenarios. Every successful Ledger action runs all three audits."""
from copy import deepcopy
from fractions import Fraction
from math import ceil
from pathlib import Path
from random import Random
import subprocess
import unittest

from ledger import Ledger, Leg, Market, Rejected, SCALE


def funded(price=100, cap=2, reserve=2, receiver_cash=600):
    w = Ledger({1: price*SCALE, 2: 100*SCALE})
    for who, amount in (("maker", 50_000), ("backer", receiver_cash), ("unrelated", 60)):
        w.apply("deposit", who, amount)
    w.apply("configure_exposure_budget", 1, cap, 0)
    w.apply("commit_backstop", "backer", "backer", "receiver", 1, receiver_cash, cap, reserve, 10)
    return w


def enter(w, name, cash, side=1, owner="trader"):
    w.apply("create_isolated", name, 1, owner)
    w.apply("deposit", name, cash+1)
    w.apply("fill", name, "maker", 1, side, w.markets[1].price, 2)
    assert w.accounts[name].cash == cash


class IndividualTakeovers(unittest.TestCase):
    def refused(self, w, reason, *action):
        original = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, reason):
            w.apply(*action)
        self.assertEqual(w.__dict__, original)

    def test_protected_residuals_combine_only_for_the_same_trader(self):
        w = funded(cap=3)
        for name, owner in (("first", "alice"), ("second", "bob"), ("third", "alice")):
            enter(w, name, 10, owner=owner)
        w.apply("mark", 1, 906*SCALE//10, 0)
        self.assertEqual(w.health("first")[:2], (3*SCALE//5, -393*SCALE//100))
        original_peer = deepcopy(w.accounts["maker"])
        for name in ("first", "second"):
            w.apply("takeover", 1, name, "receiver")
        self.assertEqual(w.residual_fractions, {"alice": 600_000, "bob": 600_000})
        self.assertEqual(sum(w.funded_residual_cash.values()), 0)
        w.apply("takeover", 1, "third", "receiver")
        self.assertEqual(w.residual_fractions, {"alice": 200_000, "bob": 600_000})
        self.assertEqual(w.funded_residual_cash, {"alice": 1, "bob": 0})
        self.assertEqual((w.markets[1].pool, w.markets[1].pool_fraction, w.markets[1].dust), (28, 200_000, 0))
        self.assertEqual(w.accounts["receiver"].legs[1].lots, 3)
        self.assertEqual(w.accounts["maker"], original_peer)
        self.assertEqual(w.accounts["unrelated"].cash, 60)
        self.refused(w, "no transferable position", "takeover", 1, "first", "receiver")
        self.refused(w, "funded trader residual", "withdraw_residual", "bob", "alice", 1)
        w.apply("withdraw_residual", "alice", "alice", 1)
        self.assertEqual(w.transfers[-1][1:], ("withdraw_residual", "alice", -1))
        self.assertEqual(w.totals()[1], (0, 28_200_000, 28_200_000, 0))

    def test_owner_cannot_combine_a_lane_fraction_before_verified_retirement(self):
        for kind in ("backstop", "maker"):
            with self.subTest(kind=kind):
                w = funded(cap=3)
                w.apply("configure_exposure_budget", 1, 4, 0)
                w.apply("deposit", "alice", 10)
                enter(w, "trader", 10, owner="alice")
                w.apply("mark", 1, 906*SCALE//10, 0)
                if kind == "backstop":
                    w.apply("commit_backstop", "alice", "alice", "lane", 1, 10, 1, 0, 10)
                    w.apply("notice_backstop", "alice", "lane")
                    w.apply("takeover", 1, "trader", "lane")
                    self.refused(w, "completed cooldown", "release_backstop", "alice", "lane")
                    w.apply("mark", 1, 812*SCALE//10, 0)
                else:
                    w.apply("takeover", 1, "trader", "receiver")
                    w.apply("mark", 1, 100*SCALE, 0)
                    w.apply("commit_maker_lane", "alice", "alice", "lane", 1, 10, 1, 0)
                    w.apply("fill", "maker", "lane", 1, -1, 100*SCALE, 2)
                    self.refused(w, "still committed", "retire_maker_lane", "alice", "lane")
                    w.apply("mark", 1, 906*SCALE//10, 0)
                w.apply("takeover", 1, "lane", "receiver")
                self.assertEqual(w.residual_fractions["alice"], 600_000)
                self.assertEqual(w.lane_fractions["lane"], 600_000)
                self.refused(w, "funded trader residual", "withdraw_residual", "alice", "alice", 1)
                if kind == "backstop":
                    self.refused(w, "completed cooldown", "release_backstop", "alice", "lane")
                    w.apply("advance_clock", 10)
                    w.apply("release_backstop", "alice", "lane")
                else:
                    w.apply("retire_maker_lane", "alice", "lane")
                self.assertNotIn("lane", w.lane_fractions)
                self.assertEqual(w.residual_fractions["alice"], 200_000)
                self.assertEqual(w.funded_residual_cash["alice"], 1)
                w.apply("withdraw_residual", "alice", "alice", 1)

    def test_active_lane_fraction_is_funded_health_and_pays_its_own_debt(self):
        for obligation in ("trading", "funding"):
            with self.subTest(obligation=obligation):
                w = funded(price=200, cap=3)
                w.apply("configure_exposure_budget", 1, 4, 0)
                w.apply("deposit", "alice", 20)
                w.apply("commit_maker_lane", "alice", "alice", "lane", 1, 20, 1, 0)
                w.apply("fill", "maker", "lane", 1, -1, 200*SCALE, 2)
                w.apply("mark", 1, 1856*SCALE//10, 0)
                w.apply("takeover", 1, "lane", "receiver")
                self.assertEqual((w.accounts["lane"].cash, w.lane_fractions["lane"]), (5, 600_000))
                w.apply("mark", 1, 50*SCALE, 0)
                w.apply("fill", "maker", "lane", 1, -1, 50*SCALE, 2)
                w.apply("mark", 1, 100*SCALE, 50*SCALE)
                self.assertEqual(w.health("lane")[:2], (5_600_000, 600_000))
                self.refused(w, "healthy", "takeover", 1, "lane", "receiver")
                price, index = (496*SCALE//10, 0) if obligation == "trading" else (50*SCALE, 4*SCALE//10)
                w.apply("mark", 1, price, index)
                w.apply("collect", "lane")
                self.assertEqual((w.accounts["lane"].cash, w.lane_fractions["lane"]), (5, 200_000))
                self.assertEqual(w.accounts["lane"].legs[1].claim(w.markets[1]), 0)
                self.assertEqual(w.withdrawable("lane"), 0)
                w.apply("fill", "maker", "lane", 1, 1, price, 2)
                w.apply("retire_maker_lane", "alice", "lane")
                self.assertEqual((w.accounts["alice"].cash, w.residual_fractions["alice"]), (5, 200_000))

    def test_flat_default_exhausts_lane_fraction_before_using_insurance(self):
        w = funded(price=200, cap=3)
        w.apply("configure_exposure_budget", 1, 4, 0)
        w.apply("deposit", "alice", 20)
        w.apply("commit_maker_lane", "alice", "alice", "lane", 1, 20, 1, 0)
        w.apply("fill", "maker", "lane", 1, -1, 200*SCALE, 2)
        w.apply("mark", 1, 1856*SCALE//10, 0)
        w.apply("takeover", 1, "lane", "receiver")
        w.apply("mark", 1, 50*SCALE, 0)
        w.apply("fill", "maker", "lane", 1, -1, 50*SCALE, 2)
        w.apply("mark", 1, 45*SCALE, 0)
        w.apply("collect", "lane")
        self.assertEqual((w.accounts["lane"].cash, w.lane_fractions["lane"]), (0, 600_000))
        w.apply("mark", 1, 446*SCALE//10, 0)
        self.refused(w, "nonnegative isolated equity", "record_default", "lane", 1)
        w.apply("mark", 1, 44*SCALE, 0)
        w.apply("fill", "maker", "lane", 1, 1, 44*SCALE, 2)
        w.apply("record_default", "lane", 1)
        self.assertEqual(w.default_evidence[-1][-1], 400_000)
        w.apply("set_initial_insurance_limit", 1, 1)
        w.apply("insurance_top_up", 1, 1)
        for op, extra in (("reserve_insurance", [SCALE]), ("writeoff_flat", [])):
            self.refused(w, "exhausted flat debtor", op, 1, 1, "lane", *extra)
        w.apply("collect", "lane")
        self.assertEqual((w.lane_fractions["lane"], w.accounts["lane"].legs[1].trading), (0, -400_000))
        w.apply("reserve_insurance", 1, 1, "lane", 400_000)
        w.apply("writeoff_flat", 1, 1, "lane")
        w.apply("settle_insurance", 1, 1, "lane")
        self.assertEqual(w.markets[1].insurance_refund, 600_000)

    def test_face_equity_threshold_exact_equality_and_receiver_netting(self):
        w = funded(price=95)
        enter(w, "short", 10, side=-1)
        self.refused(w, "healthy", "takeover", 1, "short", "receiver")
        w.apply("mark", 1, 100*SCALE, 0)
        self.assertEqual(w.health("short")[1], 0)
        w.apply("takeover", 1, "short", "receiver")
        self.assertEqual(w.funded_residual_cash["trader"], 5)
        enter(w, "long", 10)
        w.apply("mark", 1, 90*SCALE, 0)
        self.assertEqual(w.health("long")[0], 0)
        w.apply("takeover", 1, "long", "receiver")
        closed = w.accounts["receiver"].legs[1]
        self.assertEqual((closed.lots, closed.trading, closed.funding), (0, 10*SCALE, 0))
        self.assertEqual(w.funded_residual_cash["trader"], 5)
        self.assertEqual(len(w.insurance_movements), 0)

    def test_full_deficit_draw_and_failed_receiver_or_insurance_leave_base_owned(self):
        w = funded(cap=1)
        for name in ("a", "b"):
            enter(w, name, 10)
        w.apply("mark", 1, 896*SCALE//10, 0)
        self.refused(w, "insufficient funded insurance", "takeover", 1, "a", "receiver")
        w.apply("set_initial_insurance_limit", 1, 1)
        w.apply("insurance_top_up", 1, 1)
        w.apply("takeover", 1, "a", "receiver")
        self.assertEqual((w.markets[1].insurance_funded, w.markets[1].insurance_refund), (0, 600_000))
        self.assertEqual(w.takeovers[0]["deficit"], 400_000)
        self.assertEqual(w.totals()[1], (0, 10_400_000, 11*SCALE, 600_000))
        self.assertFalse(w.markets[1].restricted)
        self.refused(w, "receiver capacity", "takeover", 1, "b", "receiver")
        w.apply("record_default", "b", 1)
        self.assertTrue(w.markets[1].restricted)
        self.refused(w, "receiver capacity", "takeover", 1, "b", "receiver")
        self.assertEqual(w.accounts["b"].legs[1].lots, 1)
        self.refused(w, "backstop commitment is locked", "withdraw", "receiver", 1)

    def test_stress_reserve_and_insufficient_pool_refuse_atomically(self):
        w = funded(receiver_cash=10)
        enter(w, "a", 10)
        w.apply("mark", 1, 906*SCALE//10, 0)
        self.refused(w, "receiver funded margin", "takeover", 1, "a", "receiver")
        w = funded(price=10)
        enter(w, "b", 1)
        w.apply("mark", 1, 1000*SCALE, 989*SCALE)
        self.assertEqual(w.health("b")[0], 2*SCALE)
        self.refused(w, "insufficient funded market pool", "takeover", 1, "b", "receiver")
        self.assertFalse(w.markets[1].restricted)
        w.apply("recovery", 1, 1)
        w.apply("takeover", 1, "b", "receiver")
        self.assertEqual(w.funded_residual_cash["trader"], 2)
        self.assertEqual(w.accounts["receiver"].legs[1].checkpoint, 989*SCALE)
        self.assertEqual(w.accounts["maker"].legs[1].pending(989*SCALE), 989*SCALE)

    def test_gap_crosses_maintenance_and_requires_the_full_two_hundred(self):
        # One lot denotes 0.1 BTC. The trader deposits the two-atom taker fee separately.
        w = funded(price=10_000, cap=1, receiver_cash=1_200)
        w.apply("create_isolated", "btc", 1, "alice")
        w.apply("deposit", "btc", 1_002)
        w.apply("fill", "btc", "maker", 1, 1, 10_000*SCALE, 2)
        w.apply("mark", 1, 9_500*SCALE, 0)
        self.assertEqual(w.health("btc")[:2], (500*SCALE, 25*SCALE))
        w.apply("mark", 1, 8_800*SCALE, 0)
        self.assertEqual(w.health("btc")[0], -200*SCALE)
        w.apply("set_initial_insurance_limit", 1, 200)
        w.apply("insurance_top_up", 1, 199)
        self.refused(w, "insufficient funded insurance", "takeover", 1, "btc", "receiver")
        w.apply("insurance_top_up", 1, 1)
        w.apply("takeover", 1, "btc", "receiver")
        self.assertEqual((w.markets[1].pool, w.markets[1].insurance_vault), (1_200, 0))
        self.assertEqual(w.accounts["receiver"].legs[1].lots, 1)

    def test_exposure_budget_and_competing_30_and_25_lot_transfers(self):
        w = funded(cap=45, receiver_cash=2_000)
        w.apply("deposit", "alternate", 800)
        self.refused(w, "exclusive market exposure budget", "commit_backstop",
                     "alternate", "alternate", "second-receiver", 1, 800, 25, 0, 10)
        w.apply("configure_exposure_budget", 1, 80, 10)
        w.apply("commit_backstop", "alternate", "alternate", "second-receiver", 1, 800, 25, 0, 10)
        self.refused(w, "exclusive market exposure budget", "configure_exposure_budget", 1, 79, 10)
        for who, lots in (("a", 30), ("b", 25)):
            w.apply("create_isolated", who, 1)
            w.apply("deposit", who, 10*lots+1)
            w.apply("fill", who, "maker", 1, lots, 100*SCALE, 2)
        w.apply("mark", 1, 90*SCALE, 0)
        w.apply("takeover", 1, "a", "receiver")
        self.refused(w, "receiver capacity", "takeover", 1, "b", "receiver")
        w.apply("takeover", 1, "b", "second-receiver")
        self.assertEqual([w.accounts[k].legs[1].lots for k in ("receiver", "second-receiver")], [30, 25])

    def test_notice_remains_executable_until_effective_and_exposure_survives(self):
        w = funded()
        for name in ("a", "b"):
            enter(w, name, 10)
        w.apply("advance_clock", 10)
        w.apply("notice_backstop", "backer", "receiver")
        self.refused(w, "fresh notice", "notice_backstop", "backer", "receiver")
        w.apply("advance_clock", 15)
        self.refused(w, "completed cooldown", "release_backstop", "backer", "receiver")
        w.apply("mark", 1, 90*SCALE, 0)
        w.apply("takeover", 1, "a", "receiver")
        w.apply("advance_clock", 20)
        self.refused(w, "still has obligations", "release_backstop", "backer", "receiver")
        self.refused(w, "notice effective", "takeover", 1, "b", "receiver")
        self.assertEqual(w.accounts["receiver"].legs[1].lots, 1)
        other = funded()
        other.apply("notice_backstop", "backer", "receiver")
        other.apply("advance_clock", 10)
        self.refused(other, "owner", "release_backstop", "unrelated", "receiver")
        other.apply("release_backstop", "backer", "receiver")
        self.assertEqual(other.accounts["backer"].cash, 600)

    def test_takeover_preserves_funded_cash_and_positive_claim_in_default_epoch(self):
        w = funded(price=10)
        enter(w, "debtor", 1)
        enter(w, "trader-position", 1)
        w.apply("mark", 1, 8*SCALE, 0)
        w.apply("fill", "debtor", "maker", 1, -1, 9*SCALE, 2)
        self.assertEqual((w.accounts["debtor"].cash, w.accounts["debtor"].legs[1].lots), (0, 0))
        w.apply("record_default", "debtor", 1)
        w.apply("recovery", 1, 1)
        w.apply("mark", 1, 100*SCALE, 89*SCALE)
        self.assertEqual(w.health("trader-position")[:2], (2*SCALE, -3*SCALE))
        before = w.totals()[1]
        w.apply("takeover", 1, "trader-position", "receiver")
        m = w.markets[1]
        flat = w.accounts["trader-position"].legs[1]
        self.assertEqual((flat.lots, flat.claim(m), m.pool), (0, SCALE, 1))
        self.assertEqual((w.funded_residual_cash["trader"], w.residual_fractions["trader"]), (1, 0))
        self.assertEqual((w.takeovers[-1]["frozen"], w.takeovers[-1]["claim_epoch"]), (SCALE, m.default_epoch))
        self.assertEqual(w.totals()[1], before)
        self.refused(w, "default gate", "pay", "trader-position", 1, 1, 1)
        w.apply("withdraw_residual", "trader", "trader", 1)
        live = w.markets[1]
        self.assertEqual((w.accounts["trader-position"].legs[1].claim(live), live.pool), (SCALE, 1))
        self.assertEqual(w.accounts["debtor"].legs[1].claim(live), -SCALE)

    def test_rust_valuation_against_independent_average_entry(self):
        # Exact rational cash flows also exercise receivers already long, short or flat.
        for quantum in (1, 10**6):
            rng = Random(70015)
            commands, expected = [], []
            for case in range(1024):
                q = rng.choice([-3, -2, -1, 1, 2, 3])
                entry, mark, back_entry = [rng.randint(40, 150)*SCALE for _ in range(3)]
                index = rng.randint(-2*SCALE, 2*SCALE)
                cash, back_cash = rng.randrange(20), rng.randrange(110)
                trade, funding = [rng.randrange(-3*SCALE, 3*SCALE) for _ in range(2)]
                back_q, cap = rng.randrange(-3, 4), rng.randrange(1, 7)
                reserved, stress = rng.randrange(2), rng.randrange(5)
                carry = rng.randrange(SCALE)
                pool, restricted = rng.randrange(20*SCALE), rng.randrange(2)
                fields = (q, entry*quantum, cash, trade*quantum, funding*quantum, mark*quantum,
                          index*quantum, back_q, back_entry*quantum, back_cash, cap, reserved, stress, carry*quantum, pool*quantum, restricted)
                lane, back = (rng.randrange(SCALE), rng.randrange(SCALE)) if case >= 512 else (0, 0)
                if case >= 512:
                    fields += (lane*quantum, back*quantum)
                commands.append("takeover " + " ".join(map(str, fields)))
                m = Market(mark, index=index)
                old = Leg(q, Fraction(entry), trading=trade, funding=funding)
                receiver = Leg(back_q, Fraction(back_entry) if back_q else Fraction())
                equity = cash*SCALE + lane + old.claim(m)
                surplus = equity*10_000 - abs(q)*mark*500
                receiver.fill(q, mark, index)
                requirement = ceil(Fraction(abs(receiver.lots)*mark, 10*SCALE))
                if (surplus > 0 or abs(receiver.lots) + reserved > cap or
                        back_cash*SCALE + back + min(0, receiver.claim(m)) < (requirement+stress)*SCALE):
                    expected.append("reject")
                    continue
                old.fill(-q, mark, index)
                old.net_realized()
                face = old.claim(m)
                frozen = bool(restricted and face > 0)
                closed_trading, closed_funding = old.trading, old.funding
                if face > pool and not frozen:
                    expected.append("reject")
                    continue
                if not frozen:
                    paid = max(face, -cash*SCALE-lane)
                    old.apply_subatoms(paid)
                    pool -= paid
                funded = max(0, equity - (face if frozen else 0))
                whole, remainder = divmod(funded + carry, SCALE)
                values = (q, equity*quantum, surplus*quantum, closed_trading*quantum, closed_funding*quantum,
                          receiver.lots, receiver.lots*receiver.entry*quantum,
                          receiver.lots*receiver.checkpoint*quantum, receiver.trading*quantum,
                          receiver.funding*quantum, whole, remainder*quantum, old.trading*quantum, old.funding*quantum,
                          max(0, -old.claim(m))*quantum, pool*quantum, int(frozen))
                expected.append(" ".join(str(int(v)) for v in values))
            self.assertGreater(len(commands) - expected.count("reject"), 50)
            self.assertGreater(expected.count("reject"), 50)
            cmd = ["cargo", "run", "--quiet", "--locked", "--offline", "--manifest-path",
                   str(Path(__file__).resolve().parents[2] / "crates/financial-core/Cargo.toml"), "--example", "oracle_compare"]
            if quantum != 1:
                cmd.extend(["--features", "fine-index"])
            actual = subprocess.run(cmd, input="\n".join(commands)+"\n", text=True, capture_output=True, check=True)
            rows = actual.stdout.splitlines()
            self.assertEqual(len(rows), len(commands))
            for row, wanted, command in zip(rows, expected, commands):
                self.assertEqual("reject" if row.startswith("reject ") else row, wanted, command)
