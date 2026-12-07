"""Replay the merged reference ledger with one final positive funding fraction."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Ledger, Rejected, SCALE  # noqa: E402

ledger = Ledger({0: 100 * SCALE})
apply = ledger.apply
apply("deposit", "operator", 1000)
apply("configure_exposure_budget", 0, 10, 0)
apply("commit_maker_lane", "operator", "operator", "lane", 0, 1000, 10, 0)
apply("create_isolated", "trader", 0)
apply("deposit", "trader", 100)
apply("fill", "trader", "lane", 0, 1, 100 * SCALE, 2)
apply("mark", 0, 100 * SCALE, 2 * SCALE // 5)
apply("fill", "trader", "lane", 0, -1, 100 * SCALE, 2)
apply("collect", "trader")
apply("pay", "lane", 0, 1, 0)
market = ledger.markets[0]
lane = ledger.accounts["lane"]
assert (lane.cash, lane.legs[0].lots, lane.legs[0].funding) == (1000, 0, 2 * SCALE // 5)
assert (market.pool_fraction, market.dust) == (2 * SCALE // 5, 3 * SCALE // 5)
try:
    apply("retire_maker_lane", "operator", "lane")
except Rejected as exc:
    assert str(exc) == "maker lane still committed"
else:
    raise AssertionError("retired a live fractional claim")
ledger.audit()
print("flat lane cash=1000, unpaid claim=0.4, settlement allocation=0.4, dust=0.6; retirement refused")
