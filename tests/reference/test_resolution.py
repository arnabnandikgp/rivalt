import subprocess
import unittest
from copy import deepcopy
from pathlib import Path
from random import Random

from ledger import Rejected, SCALE
from resolution import alternatives, closed_market, fractional_refunds, protected


class ResolutionTests(unittest.TestCase):
    def test_insurance_carry_and_recovery_alternatives(self):
        first, second = fractional_refunds()
        self.assertEqual((first["refund"], second["refund"]), ("600000", "200000"))
        self.assertEqual((first["insurance_funded"], second["insurance_funded"]), ("249", "249"))
        self.assertEqual((first["dust"], second["dust"]), ("0", "0"))
        third = fractional_refunds(rollover=True)[2]
        self.assertEqual((third["insurance_funded"], third["refund"], third["dust"]), ("248", "800000", "0"))
        paths = alternatives()
        self.assertEqual((paths["insurance"]["available"], paths["impairment"]["available"]), ("210", "10"))
        self.assertEqual([p["winner_cash"] for p in paths.values()], ["1000", "1000"])

    def test_rollback_cap_surplus_epoch_and_journal_provenance(self):
        key = (1,1,"short-0")
        w = closed_market(SCALE//2, source=1)
        protected(w, ("reserve_insurance", *key, 2*SCALE))
        protected(w, ("reserve_insurance", *key, SCALE//2-1))
        protected(w, ("reserve_insurance", 1,2,"short-0",SCALE))
        w.apply("reserve_insurance", *key, SCALE)
        protected(w, ("reserve_insurance", *key, SCALE))
        protected(w, ("settle_insurance", *key))
        w.apply("writeoff_flat", *key)
        protected(w, ("impair_only_claim", *key, "winner"))
        w.apply("settle_insurance", *key)
        for corrupt in ("journal","refund","debit"):
            bad = deepcopy(w)
            if corrupt == "journal":
                bad.journal.pop()
            elif corrupt == "refund":
                # This preserves funded allocations and T/S/X but diverts an insurance liability to available resources.
                bad.markets[1].insurance_refund -= 1
                bad.markets[1].pool_fraction += 1
            else:
                bad.insurance_movements.pop()
            with self.assertRaises(Rejected):
                bad.audit()

    def test_gross_limit_survives_real_refund_until_finalization(self):
        w=closed_market(10*SCALE,count=2,cap=60)
        first=(1,1,"short-0")
        second=(1,1,"short-1")
        w.apply("reserve_insurance",*first,50*SCALE)
        w.apply("writeoff_flat",*first)
        w.apply("settle_insurance",*first)
        self.assertEqual(w.gross_draws(1,0),50)
        w.apply("advance_clock",7200)
        protected(w,("reserve_insurance",*second,30*SCALE))
        w.apply("finalized_funding_epoch",1,1)
        w.apply("reserve_insurance",*second,30*SCALE)
        self.assertEqual(w.gross_draws(1,1),30)

    def test_rust_and_independent_ledger(self):
        for quantum in (1, 10**6):
            rng = Random(62017)
            inputs, results = [], []
            for i in range(128):
                face = rng.randint(1, 80*SCALE)
                bound = face + rng.randint(0, 12*SCALE)
                cap = rng.randint(0,110)
                source = rng.randint(1,120)
                # Build two actual matched defaults. The first creates a carry owned by the same fund.
                cap = max((face+SCALE-1)//SCALE,cap)
                w = closed_market(face, count=2, source=source+100,cap=cap)
                first = (1,1,"short-0")
                w.apply("reserve_insurance", *first, face)
                w.apply("writeoff_flat", *first)
                w.apply("settle_insurance", *first)
                gross_before = w.gross_draws(1,0)
                if i % 2:
                    w.apply("finalized_funding_epoch",1,1)
                key = (1,1,"short-1")
                m = w.markets[1]
                row = [face*quantum,bound*quantum,cap,m.insurance_vault,m.insurance_funded,w.vault,
                       (m.pool*SCALE + m.pool_fraction)*quantum,m.insurance_refund*quantum,gross_before,m.funding_epoch]
                inputs.append("insurance-case "+" ".join(map(str,row)))
                def totals():
                    return w.totals()[1][1:]
                def delta(before):
                    return [int((v-old)*quantum) for v,old in zip(totals(),before)]
                opening=totals()
                try:
                    w.apply("reserve_insurance", *key, bound)
                except Rejected:
                    results.append("ERR")
                else:
                    m = w.markets[1]
                    values=[m.insurance_vault,m.insurance_funded,w.vault,w.resolution_cases[key]["held"]*quantum]+delta(opening)
                    before=totals()
                    w.apply("writeoff_flat", *key)
                    values.extend(delta(before))
                    before=totals()
                    w.apply("settle_insurance", *key)
                    m = w.markets[1]
                    values.extend([m.insurance_vault,m.insurance_funded,w.vault,(m.pool*SCALE+m.pool_fraction)*quantum,m.insurance_refund*quantum])
                    values.extend(delta(before))
                    values.extend([0,w.gross_draws(1,m.funding_epoch)])
                    results.append(" ".join(str(int(x)) for x in values))
                # A separate, completely enumerated single-claim economy supplies the haircut comparator.
                v=closed_market(face)
                v.apply("writeoff_flat",1,1,"short-0")
                old = v.accounts["winner"].legs[1].claim(v.markets[1])
                v.apply("impair_only_claim",1,1,"short-0","winner")
                new = v.accounts["winner"].legs[1].claim(v.markets[1])
                inputs.append("impair-case "+" ".join(map(str,[int(face*quantum),int(old*quantum),0,0,0,0,0,0,0,0])))
                results.append(" ".join(map(str,[0,int(new*quantum),face*quantum,-face*quantum,int((new-old)*quantum),int((old-new)*quantum)])))
            cmd=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(Path(__file__).resolve().parents[2]/"crates/financial-core/Cargo.toml"),"--example","oracle_compare"]
            if quantum != 1:
                cmd.extend(["--features","fine-index"])
            output=subprocess.run(cmd,input="\n".join(inputs)+"\n",text=True,capture_output=True,check=True).stdout.splitlines()
            self.assertEqual(len(output),len(results))
            for row,actual,expected in zip(inputs,output,results):
                self.assertEqual("ERR" if actual.startswith("reject ") else actual, expected, row)
