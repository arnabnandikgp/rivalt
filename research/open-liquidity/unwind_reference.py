"""Economic oracle for the signed one-lot owner recovery in registry 504."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Ledger, SCALE

l = Ledger({0: 100 * SCALE})
# The reference role checks are exercised separately in fractional_exit.py.
# Here each funded participant is an isolated financial account. The signed
# SVM fixture checks authority, canonical registrations and exclusive lane limits.
for who, cash in (("trader", 1000), ("source", 1000), ("other", 200000)):
    l.apply("create_isolated", who, 0)
    l.apply("deposit", who, cash)
l.apply("fill", "trader", "source", 0, 1, 100 * SCALE, 2)
assert l.accounts["source"].legs[0].lots == -1
l.apply("fill", "source", "other", 0, 1, 101 * SCALE, 2)
assert l.accounts["source"].legs[0].lots == 0
assert l.accounts["source"].legs[0].trading == -SCALE
assert l.accounts["source"].cash == 999
assert l.accounts["other"].legs[0].lots == -1
assert l.accounts["trader"].legs[0].lots == 1
l.apply("collect", "source")
assert l.accounts["source"].cash == 998
assert l.markets[0].fees == 2
assert l.totals()[0] == (0, SCALE, SCALE, 0)
l.audit()
print("opening and recovery fees=2; payer cash=998; pool=1; net claims=1; X=0")
