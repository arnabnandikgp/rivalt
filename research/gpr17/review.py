"""Independent feasibility certificate using whole lots and integer twentieths."""

from itertools import product
import json
from pathlib import Path
import sys


def review(data, arm):
    # Derive from the control bank before the event. No candidate pricing imports.
    common = data["common"]
    shock, hold, paired, after = common["control"]
    a, b, c, z, _, _ = shock["rows"]
    x = shock["legs"]
    u = 10**12
    btc, eth = [int(i["price"]) // 10**6 for i in shock["inputs"]]
    assert (btc, eth) == (71, 80)
    assert (
        shock["receiver"]["active"] == 1
        and int(shock["receiver"]["cash"]) >= ((btc + 9) // 10) + 1
    )
    assert hold["inputs"][1]["hold"] == paired["inputs"][1]["hold"] == 1
    assert paired["legs"] == after["legs"] == shock["legs"]

    def marked(leg, p):
        return int(leg["q"]) * p - int(leg["basis"]) // u

    debt = -marked(a, eth) - int(a["cash"])
    face = [marked(b, eth), marked(x[1], eth)]
    assert debt == 10 and face == [20, 20] and marked(c, eth) == -20
    initial = int(shock["cash"]) + marked(x[0], btc)
    mark20 = initial * 20 - btc
    start = mark20 + 20 * face[1] - eth
    assert start == 269 and marked(z, btc) == 29
    assert int(paired["rows"][1]["trading"]) == (face[0] - debt) * u
    assert int(paired["rows"][0]["q"]) == int(paired["rows"][1]["q"]) == 0
    # Which opposite can take A? Must be a short and have the required gain.
    for threshold in [0, debt]:
        assert [
            i
            for i, r in enumerate([b, c, x[1]])
            if int(r["q"]) < 0 and marked(r, eth) >= threshold
        ] == [0]
    entitlement = (sum(face) - debt) * face[1] // sum(face)
    assert entitlement == 15
    # Upper bound allows even a full ETH award. No BTC support may cross the boundary.
    assert entitlement * 20 > eth and 20 * entitlement - eth + mark20 > 0
    # Exhaust all BTC assignments and all splits of the common cash between
    # the two legs. A zero allocation to ETH maximizes the peer's surplus,
    # including over fractional assignments. No other BTC recipient consented.
    paths = []
    for moved, allocated in product([0, 1], range(int(shock["cash"]) + 1)):
        peer = (initial - allocated) * 20 - (1 - moved) * btc
        local = allocated * 20
        if peer + local > 0:
            paths.append(1 + moved)
    assert min(paths) == 2
    event = common["events"][f"journal {arm} cross commit"]
    totals = list(map(int, event["totals"]))
    assert totals[3:] == [v * u // 20 for v in (start, mark20, 0, -29 * 20, 20, 20)]
    assert int(event["effective"][2][4]) == entitlement * u
    assert int(event["effective"][1][5]) == entitlement * u
    assert common["refused"] == 13
    return dict(
        arm=arm,
        gate="extra_healthy_lots_on_matched_cuts",
        cut="ETH80_BTC71",
        healthy_at_common_input=["B.ETH", "X.BTC"],
        A_forced=["B.ETH"],
        candidate_forced=["B.ETH", "X.BTC"],
        minimum_forced=min(paths),
        A_reopened=False,
        post_restriction_healthy_forced=1,
        event=event["digest"],
        genesis=[r["genesis"] for r in data["banks"]],
        surplus_twentieths=[
            start,
            mark20 + 20 * entitlement - eth,
            mark20,
            20 * initial,
        ],
        minimum_extra_whole_cash=1 + (-mark20) // 20,
    )


if __name__ == "__main__":
    data = json.loads(Path(sys.argv[1]).read_text())
    for arm in "PG":
        print(json.dumps(review(data, arm)))
