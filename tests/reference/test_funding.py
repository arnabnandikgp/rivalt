import subprocess
import unittest
from fractions import Fraction
from random import Random
from pathlib import Path
from funding import RATE, differential_cases, holder_scenario, funding_payment

ROOT = Path(__file__).resolve().parents[2]


class FundingMath(unittest.TestCase):
    def test_turnover_preserves_epoch_attribution(self):
        self.assertEqual(holder_scenario(), [-6,-6,12])

    def test_open_funding_gain_nets_trading_loss_before_payment(self):
        result = funding_payment(7_123_456_789)
        self.assertEqual(result["atoms"], "10")
        self.assertEqual(result["checked"]["funding"], "14246913578000")
        self.assertEqual(result["paid"]["funding"], "246913578000")
        self.assertEqual(result["paid"]["pool"], "4246913578000")
        self.assertEqual(result["paid"]["dust"], "753086422000")

    def test_quantized_epoch_against_rational_ledger(self):
        cases = [row for seed in range(48) for row in differential_cases(seed)]
        args = ["cargo","run","--quiet","--locked","--offline","--manifest-path",
                str(ROOT/"crates/financial-core/Cargo.toml"),"--example","funding_math"]
        result = subprocess.run(args,input="\n".join(c for c,_ in cases)+"\n",text=True,capture_output=True,check=True)
        self.assertEqual(len(result.stdout.splitlines()),len(cases))
        for (cmd,(ticks,fraction)), row in zip(cases,result.stdout.splitlines()):
            t,r,d=map(int,row.split())
            self.assertEqual((t,Fraction(r,d)),(ticks,fraction),cmd)

        rng=Random(733)
        inputs=[]
        expected=[]
        for i in range(384):
            p=rng.randrange(1,10**15)
            distance=rng.randint(-p+1,p-1)
            bid=max(1,min(10**15,p+distance))
            ask=min(10**15,bid+i)
            value=Fraction(max(0,bid-p)-max(0,p-ask),p)*RATE
            inputs.append(f"premium {p} {bid} {ask} 10000")
            expected.append((int(value),value-int(value),p))
        result=subprocess.run(args,input="\n".join(inputs)+"\n",text=True,capture_output=True,check=True)
        self.assertEqual(len(result.stdout.splitlines()),len(inputs))
        for (wanted,fraction,p),row in zip(expected,result.stdout.splitlines()):
            rate,remainder=map(int,row.split())
            self.assertEqual((rate,Fraction(remainder,p)),(wanted,fraction))

    def test_fractional_route_vwap_full_range(self):
        rng=Random(174)
        commands=[]
        expected=[]
        for i in range(384):
            lots=rng.choice([1,3,10**8,rng.randint(1,10**8)])
            mark=rng.randint(1,10**15)
            ref=lots*mark
            bid=rng.randint(max(lots,ref//2),min(lots*10**15,2*ref))
            ask=rng.randint(bid,min(lots*10**15,2*ref))
            rate=RATE*Fraction(max(bid-ref,0)-max(ref-ask,0),ref)
            expected.append((int(rate),rate-int(rate)))
            commands.append(f"gross {mark} {lots} {bid} {ask} 10000")
        args=["cargo","run","--quiet","--locked","--offline","--manifest-path",str(ROOT/"crates/financial-core/Cargo.toml"),"--example","funding_math"]
        output=subprocess.run(args,input="\n".join(commands)+"\n",text=True,capture_output=True,check=True).stdout.splitlines()
        self.assertEqual(len(output),len(commands))
        for command,row,want in zip(commands,output,expected):
            rate,remainder,den=map(int,row.split())
            self.assertEqual((rate,Fraction(remainder,den)),want,command)
