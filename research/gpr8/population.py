"""Python expected outcomes per market and release Rust economic comparator.
No cross-collateral transfers, no outstanding fee balances. Integer atom fixtures.
"""

from collections import defaultdict
from fractions import Fraction as Q
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
BINARY = HERE.parents[1] / "target/controls/debug/gpr8-cells"


def compare(rows, pct, lanes):
    # Interleaved independent wallets. Partition only after exact fee-free entry
    # state is established. Maker inventory balances the entire trader side.
    total = rows * pct // 100
    records = []
    wire = []
    for market, price in enumerate((55, 75, 95)):
        sign = -1 if market == 1 else 1
        index = market - 1
        entry = price + 33 * sign
        users = []
        cells = defaultdict(list)
        for i in range(market, rows, 3):
            number = i // 3
            q = sign * (1 + (number * 7 + i // 73) % 3)
            cash = abs(q) * (20 + (number * 11 + i // 31) % 7 if i < total else 50)
            net = q * (price - entry - index)
            assert (cash + net < 0) == (i < total)
            users.append((q, cash, net))
            if cash + net < 0:
                cells[(number * 5 + market) % 8].append((q, cash, net))
        quantity = sum(q for q, c, t in users)
        makers = [
            -sign * (abs(quantity) // lanes + int(i < abs(quantity) % lanes)) for i in range(lanes)
        ]
        face = [q * (price - entry - index) for q in makers]
        assert sum(makers) + quantity == sum(face) + sum(t for _, _, t in users) == 0
        assert all(abs(q) > 3 for q in makers)
        # No equal-sized opposite for a release full-pair close on these books.
        lots = sum(abs(q) for q, c, t in users if c + t < 0)
        loss = sum(-c - t for q, c, t in users if c + t < 0)
        cap = 10 * lots
        custody = sum(c for _, c, _ in users) + 50 * abs(quantity) + cap
        wire.append(" ".join(map(str, [market, price, index, entry, lots, loss, len(cells)])))
        groups = []
        for key, items in sorted(cells.items()):
            qty = sum(q for q, c, t in items)
            cash = sum(c for q, c, t in items)
            gap = sum(-c - t for q, c, t in items)
            groups.append((len(items), qty, cash, gap))
            wire.append(
                " ".join(
                    map(str, [key, len(items), gap, *[v for q, c, _ in items for v in (q, c)]])
                )
            )
        for coverage in (0, 50, 100):
            for capacity in (0, 50, 100):
                # Conditional sequential envelope only. Global hold and actual
                # accounts may require one atomic package before a default record.
                insurance = loss * coverage // 100
                initial = insurance
                room = lots * capacity // 100
                moved = 0
                settled = 0
                active = custody
                outstanding = loss
                claims = sum(face) + sum(t for _, _, t in users)
                live = quantity
                closed = 0
                journal = 0
                for size, q, c, d in groups:
                    if d > insurance or abs(q) > room:
                        continue
                    closed += size
                    moved += q
                    live -= q
                    room -= abs(q)
                    active -= c
                    settled += c + d
                    insurance -= d
                    outstanding -= d
                    claims -= q * (price - entry - index)
                    journal += d  # actual insurance transfer
                    journal -= -q * (price - entry - index) - c  # debt retired
                    assert sum(makers) + live + moved == 0
                    assert claims - settled + journal == 0
                    assert active + settled + insurance == custody + initial
                    assert room >= 0 and insurance >= 0 and cap * 10 >= abs(moved) * price
                # Separate haircut hypothesis only with a real receiver for
                # all lots. Every losing account pays its own debt first.
                collected = sum(min(c, -t) for q, c, t in users)
                assert sum(face) - collected == loss
                reserve = collected + initial
                if capacity == 100:
                    assert custody - collected + reserve == custody + initial
                    # Write off each default and proportionately extinguish
                    # unsupported face. Derive X from the three operations.
                    awards = [Q(v * reserve, sum(face)) for v in face]
                    impaired = sum(v - a for v, a in zip(face, awards))
                    assert sum(awards) == reserve and all(0 <= a <= v for a, v in zip(awards, face))
                    assert sum(awards) - reserve + initial - loss + impaired == 0
                    assert (
                        sum(makers) + sum(q for q, c, t in users if c + t >= 0) + sign * lots == 0
                    )
                records.append(
                    dict(
                        market=market,
                        rows=rows,
                        insolvent_pct=pct,
                        makers=lanes,
                        borrowers=sum(g[0] for g in groups),
                        cells=len(groups),
                        lots=lots,
                        loss=loss,
                        insurance_pct=coverage,
                        capacity_pct=capacity,
                        covered_accounts=closed,
                        residual_lots=lots - abs(moved),
                        residual_gap=outstanding,
                        face=sum(face),
                        hypothetical_reserve=reserve if capacity == 100 else None,
                    )
                )
    assert sum(r["borrowers"] for r in records[::9]) == total
    return records, wire


def run():
    data = []
    wire = []
    for rows in (500, 1500, 5000, 10000):
        for pct in (1, 10, 25, 50, 75):
            for lanes in (8, 16, 32):
                case, inputs = compare(rows, pct, lanes)
                data.extend(case)
                if lanes == 8:
                    wire.extend(inputs)
    out = subprocess.run(
        [BINARY], input="\n".join(wire) + "\n", text=True, check=True, capture_output=True
    )
    pairs = sum(
        d["borrowers"]
        for d in data
        if d["makers"] == 8 and d["capacity_pct"] == d["insurance_pct"] == 100
    )
    assert int(out.stdout) == pairs
    print(
        "Rust release grouped closures, member projections, duplicate checks and ADL limits", pairs
    )
    return data


if __name__ == "__main__":
    import csv

    series = run()
    with (HERE / "evidence/population.csv").open("w") as f:
        writer = csv.DictWriter(f, fieldnames=series[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(series)
