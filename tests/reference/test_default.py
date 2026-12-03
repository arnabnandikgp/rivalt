"""Default evidence comes from a real funded isolated account and matched open lots."""
from copy import deepcopy
import unittest

from ledger import Ledger, Rejected, SCALE


def venue():
    w = Ledger({0: 100*SCALE, 1: 100*SCALE})
    w.apply("create_isolated", "eth-short", 1)
    for who, amount in (("eth-short", 10), ("hedge", 40), ("btc-maker", 100), ("btc-only", 100), ("btc-peer", 100)):
        w.apply("deposit", who, amount)
    w.apply("fill", "hedge", "eth-short", 1, 1, 100*SCALE, 0)
    w.apply("fill", "hedge", "btc-maker", 0, 1, 100*SCALE, 0)
    return w


class DefaultCases(unittest.TestCase):
    def test_scope_proof_and_atomic_failure(self):
        w = venue()
        # At this mark E=0 for the isolated short. Pool remains empty.
        w.apply("mark", 1, 110*SCALE, 0)
        with self.assertRaisesRegex(Rejected, "nonnegative"):
            w.apply("record_default", "eth-short", 1)
        w.apply("mark", 1, 150*SCALE, 0)
        w.apply("mark", 0, 50*SCALE, 0)
        with self.assertRaisesRegex(Rejected, "isolated evidence"):
            w.apply("record_default", "hedge", 0)
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, "record verified isolated deficit"):
            w.apply("collect", "eth-short")
        self.assertEqual(w.__dict__, before)
        with self.assertRaises(Rejected):
            w.apply_atomic([("record_default", "eth-short", 1), ("withdraw", "eth-short", 1)])
        self.assertEqual(w.__dict__, before)
        w.apply("record_default", "eth-short", 1)
        self.assertEqual(w.default_evidence[-1][1:], (1, 1, 2, "eth-short", 40*SCALE))
        self.assertEqual(w.health("hedge")[0],40*SCALE)
        self.assertEqual(w.monitored_health("hedge")[0],-10*SCALE)
        self.assertGreater(w.health("hedge")[1],0)
        self.assertLess(w.monitored_health("hedge")[1],0)
        self.assertEqual(w.totals(), {0:(0,0,0,0),1:(0,0,0,0)})
        with self.assertRaisesRegex(Rejected, "already restricted"):
            w.apply("record_default","eth-short",1)
        with self.assertRaises(Rejected):
            w.apply("fill","hedge","btc-maker",0,1,50*SCALE,0)
        with self.assertRaises(Rejected):
            w.apply("withdraw","hedge",1)
        w.apply("fill","btc-only","btc-peer",0,1,50*SCALE,0)
        w.apply("withdraw","btc-only",95)
        self.assertEqual(w.accounts["btc-only"].cash,5)
        self.assertFalse(w.markets[0].restricted)

    def test_def06_only_the_restricted_positive_claim_is_discounted(self):
        from fractions import Fraction
        w = Ledger({0: 250*SCALE, 1: 150*SCALE})
        w.apply("create_isolated", "eth-debtor", 1)
        for who, atoms in (("hedge", 42), ("btc-maker", 200), ("eth-maker", 200), ("eth-debtor", 17)):
            w.apply("deposit", who, atoms)
        w.apply("fill", "hedge", "btc-maker", 0, 1, 250*SCALE, 2)
        w.apply("fill", "hedge", "eth-maker", 1, 1, 150*SCALE, 2)
        w.apply("fill", "eth-debtor", "eth-maker", 1, -1, 150*SCALE, 2)
        w.apply("mark", 0, 200*SCALE, 0)
        w.apply("mark", 1, 200*SCALE, 0)
        hedge = deepcopy(w.accounts["hedge"])
        self.assertEqual((hedge.cash, w.health("hedge")[1:3]), (40, (20*SCALE, -10*SCALE)))
        w.apply("record_default", "eth-debtor", 1)
        for fraction, expected in ((1, 20), (Fraction(3, 5), 0), (0, -30)):
            self.assertEqual(w.monitored_health("hedge", fraction)[1], expected*SCALE)
        self.assertEqual(w.accounts["hedge"], hedge)
        self.assertEqual(w.withdrawable("hedge"), 0)
        w.audit()

    def test_restricted_closes_follow_funded_admission_then_both_valuations(self):
        w = Ledger({1: 100*SCALE})
        w.apply("create_isolated", "defaulted", 1)
        for name, amount in (("defaulted", 10), ("counter", 1000), ("full", 101),
                             ("thin", 2), ("maker", 1000), ("fresh", 500)):
            w.apply("deposit", name, amount)
        w.apply("fill", "counter", "defaulted", 1, 1, 100*SCALE, 0)
        w.apply("fill", "full", "maker", 1, 1, 100*SCALE, 2)
        w.apply("mark", 1, SCALE, 0)
        w.apply("fill", "thin", "maker", 1, 2, SCALE, 2)
        w.apply("mark", 1, 130*SCALE, 0)
        w.apply("record_default", "defaulted", 1)
        w.apply("mark", 1, 100*SCALE, 0)
        self.assertEqual(w.health("full")[1], 95*SCALE)
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, "restricted risk increase"):
            w.apply("fill", "full", "fresh", 1, -1, 94*SCALE, 2)
        self.assertEqual(w.__dict__, before)
        w.apply("fill", "full", "maker", 1, -1, 94*SCALE, 2)
        self.assertEqual((w.accounts["full"].cash, w.health("full")[1:3]), (99,(93*SCALE,93*SCALE)))
        w.apply("mark", 1, 10*SCALE, 0)
        self.assertEqual(w.monitored_health("thin"), (SCALE,0))
        before = deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected, "default-aware"):
            w.apply("fill", "thin", "maker", 1, -1, 12*SCALE, 2)
        self.assertEqual(w.__dict__, before)
        w.apply("mark", 1, 30*SCALE, 0)
        w.apply("fill", "thin", "maker", 1, -1, 30*SCALE, 2)
        self.assertEqual(w.monitored_health("thin"), (0,-3*SCALE//2))
        self.assertEqual(w.health("thin")[2:], (0,3*SCALE))
        self.assertEqual(w.accounts["thin"].legs[1].lots, 1)
        w.audit()

    def test_flat_unpaid_claim_keeps_its_dependency_and_funded_cash(self):
        w=venue()
        w.apply("deposit","eth-close",100)
        w.apply("mark",1,120*SCALE,0)
        w.apply("fill","hedge","eth-close",1,-1,120*SCALE,0)
        leg=w.accounts["hedge"].legs[1]
        self.assertEqual((leg.lots,leg.trading),(0,20*SCALE))
        w.apply("recovery",1,20)
        w.apply("record_default","eth-short",1)
        self.assertTrue(w.depends_on_restriction("hedge"))
        before=deepcopy(w.__dict__)
        with self.assertRaisesRegex(Rejected,"default gate"):
            w.apply("pay","hedge",1,20,1)
        self.assertEqual(w.__dict__,before)
        # Flat ETH credit is excluded. The other funded 30 atoms above BTC IM remain available.
        w.apply("withdraw","hedge",30)
        self.assertEqual(w.accounts["hedge"].cash,10)
        self.assertEqual(w.accounts["hedge"].legs[1].trading,20*SCALE)
        self.assertEqual(w.markets[1].pool,20)

    def test_scarce_pool_requires_claimant_or_unexpired_payment_delegate(self):
        w = Ledger({0: 100*SCALE})
        for who in ("alice", "bob", "maker-a", "maker-b", "new-a", "new-b"):
            w.apply("deposit", who, 100)
        w.apply("fill", "alice", "maker-a", 0, 1, 100*SCALE, 0)
        w.apply("fill", "bob", "maker-b", 0, 1, 100*SCALE, 0)
        w.apply("mark", 0, 150*SCALE, 0)
        w.apply("fill", "alice", "new-a", 0, -1, 150*SCALE, 0)
        w.apply("fill", "bob", "new-b", 0, -1, 150*SCALE, 0)
        w.apply("collect", "maker-a")
        self.assertEqual(w.markets[0].pool, 50)
        with self.assertRaisesRegex(Rejected, "claimant or payment delegate"):
            w.apply("pay_as", "keeper", "alice", 0, 50, 50)
        with self.assertRaisesRegex(Rejected, "owner"):
            w.apply("set_payment_delegate", "keeper", "bob", "keeper", 42)
        w.apply("set_payment_delegate", "bob", "bob", "delegate", 42)
        expired = deepcopy(w)
        expired.apply("advance_clock", 42)
        with self.assertRaisesRegex(Rejected, "claimant or payment delegate"):
            expired.apply("pay_as", "delegate", "bob", 0, 50, 50)
        w.apply("pay_as", "delegate", "bob", 0, 50, 50)
        self.assertEqual((w.accounts["alice"].cash,w.accounts["bob"].cash,w.markets[0].pool), (100,150,0))
        self.assertNotIn("delegate", w.accounts)
        with self.assertRaisesRegex(Rejected, "minimum|insufficient"):
            w.apply("pay", "alice", 0, 50, 50)
        self.assertFalse(w.markets[0].restricted)

    def test_two_fifty_atom_claims_eighty_funded_atoms_and_default_ordering(self):
        from itertools import permutations

        w = Ledger({0: 100*SCALE})
        w.apply("create_isolated", "debtor", 0)
        for name, cash in (("alice",101), ("bob",101), ("debtor",81), ("maker",1000)):
            w.apply("deposit", name, cash)
        for name in ("alice", "bob"):
            w.apply("fill", name, "maker", 0, 1, 100*SCALE, 2)
        w.apply("fill", "debtor", "maker", 0, -1, 100*SCALE, 2)
        w.apply("mark", 0, 150*SCALE, 0)
        for name in ("alice", "bob"):
            w.apply("fill", name, "maker", 0, -1, 150*SCALE, 2)
        w.apply("mark", 0, 180*SCALE, 0)
        w.apply("collect", "debtor")
        w.apply("mark", 0, 181*SCALE, 0)
        self.assertEqual(w.markets[0].pool,80)
        for sequence in permutations(("alice", "bob", "gate")):
            book = deepcopy(w)
            available, pending = 80, False
            for actor in sequence:
                if actor == "gate":
                    book.apply("record_default", "debtor", 0)
                    pending = True
                elif pending:
                    before = deepcopy(book.__dict__)
                    with self.assertRaisesRegex(Rejected,"default gate"):
                        book.apply("pay", actor, 0, 50, 1)
                    self.assertEqual(book.__dict__, before)
                else:
                    funded = min(available,50)
                    book.apply("pay", actor, 0, 50, 1)
                    available -= funded
                    self.assertEqual(book.accounts[actor].cash,99+funded)
                    self.assertEqual(book.accounts[actor].legs[0].trading,(50-funded)*SCALE)
            self.assertEqual(book.markets[0].pool,available)
            self.assertEqual(book.vault,w.vault)
            book.audit()

    def test_rust_policy_health_against_rational_accounts(self):
        import pathlib
        import random
        import subprocess
        from fractions import Fraction
        from math import ceil
        from ledger import Account, BPS, Leg

        rng = random.Random(19020)
        for quantum in (1, 10**6):
            commands, expected = [], []
            for _ in range(512):
                w = Ledger({0:SCALE, 1:SCALE, 2:SCALE})
                cash = rng.randrange(0,201)
                # Arbitrary valuation inputs. Separate scenario tests exercise funded transitions.
                account = Account(cash=cash, reserved=rng.randrange(cash+1))
                w.accounts["p"] = account
                fields = [cash,account.reserved]
                for mid, market in w.markets.items():
                    q = rng.randrange(-3,4)
                    price = rng.randint(1,200)*SCALE
                    entry = rng.randint(1,200)*SCALE if q else 0
                    index = Fraction(rng.randrange(-101,102),quantum)
                    checkpoint = Fraction(rng.randrange(-101,102),quantum) if q else 0
                    t,f = (Fraction(rng.randrange(-250,251)*SCALE,4) for _ in range(2))
                    market.price,market.index,market.restricted=price,index,bool(rng.getrandbits(1))
                    leg=Leg(q,Fraction(entry),checkpoint,t,f)
                    account.legs[mid]=leg
                    fields.extend((q,q*entry*quantum,int(q*checkpoint*quantum),int(t*quantum),int(f*quantum),
                                   price*quantum,int(index*quantum),market.mm,market.im,int(market.restricted)))
                equity,surplus,eligible,im=w.health("p")
                conservative,stress_surplus=w.monitored_health("p")
                expected.append([int(equity*quantum),int(surplus*BPS*quantum),int(eligible*quantum),ceil(im/SCALE),
                                 int(conservative*quantum),int(stress_surplus*BPS*quantum),int(any(m.restricted for m in w.markets.values()))])
                commands.append("policy-health "+" ".join(map(str,fields)))
            cmd=["cargo","run","--quiet","--offline","--locked","--manifest-path",str(pathlib.Path(__file__).resolve().parents[2]/"crates/financial-core/Cargo.toml"),"--example","oracle_compare"]
            if quantum != 1: cmd.extend(["--features","fine-index"])
            actual=subprocess.run(cmd,input="\n".join(commands)+"\n",text=True,capture_output=True,check=True)
            self.assertEqual([list(map(int,line.split())) for line in actual.stdout.splitlines()],expected)
