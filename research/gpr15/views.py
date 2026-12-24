"""Current-state risk and collateral. The prior award is always separate from funded cash."""

from collections import Counter
from copy import deepcopy
import json
import subprocess
from reconcile import fixture, U, M, apply, Market, mask_of_risk


def line(s, legs):
    reserved = min(1, s.cash // U)
    data = [s.cash, reserved]
    health = s.cash
    free = s.cash - reserved * U
    gross = 0
    for j, (a, m) in enumerate(legs):
        x = a.leg
        data.extend(
            [
                x.lots,
                x.entry * x.lots,
                x.trading,
                x.funding,
                x.lots * x.checkpoint,
                m.price,
                m.index,
            ]
        )
        health += x.claim(m)
        free += min(x.claim(m), 0)
        gross += abs(x.lots) * m.price
        if not j:
            tick = (
                (x.lots * (x.entry - x.checkpoint) - x.funding - x.trading - s.cash)
                // (U * x.lots)
                if x.lots
                else -(1 << 127)
            )
    data.extend(
        [
            health,
            health * 10000 - gross * 500,
            free,
            (gross + 10 * U - 1) // (10 * U),
            tick,
        ]
    )
    assert all(int(v) == v for v in data)
    return " ".join(map(str, map(int, data)))


def compare(before, after, price, index, peer):
    raw = mask_of_risk(before, price, index, peer)
    expected = mask_of_risk(after, price, index, peer)
    stats = Counter()
    # Conservative envelope across one price tick either side, fixed index.
    lo = mask_of_risk(after, price - M, index, peer)
    hi = mask_of_risk(after, price + M, index, peer)
    for i, (stale, actual) in enumerate(zip(raw, expected)):
        broad = lo[i] | hi[i]
        assert not actual & ~broad
        # Pending directory pages are exact scan candidates until their stamp is current.
        pending = i % 3 != 0
        hybrid = ((1 << 40) - 1) if pending else actual
        assert actual & hybrid == actual
        stats["due"] += actual.bit_count()
        stats["wrongly_included"] += (stale & ~actual).bit_count()
        stats["missed"] += (actual & ~stale).bit_count()
        stats["interval_candidates"] += broad.bit_count()
        stats["hybrid_candidates"] += hybrid.bit_count()
    return stats


def main():
    rows = fixture(10000)
    outcomes = []
    lines = []
    for e, (px, rate, peer) in enumerate(
        [(70 * U, U, 2 * U), (24 * U, -U // 2, 3 * U)], 1
    ):
        old = deepcopy(rows)
        apply(rows, Market(px, index=rate), peer, 7 * U if e == 1 else 0)
        for p, f in (
            (24 * U, -U // 2),
            (70 * U, U),
            (150 * U, 0),
            (200 * U, 2 * U),
            (3 * U, -U),
        ):
            outcomes.append(
                dict(
                    applied=e,
                    price=p // U,
                    index=f // M,
                    **compare(old, rows, p, f, 3 * U),
                )
            )
        for j, s in enumerate(rows):
            primary = (s, Market(24 * U, index=-U // 2))
            lines.append(line(s, [primary]))
            # One pooled funded balance and a second claim leg. The peer's own cash is never added.
            other = (rows[(j + 317) % len(rows)], Market(130 * U, index=3 * U))
            lines.append(line(s, [primary, other]))
    core = subprocess.run(
        ["target/gpr15/risk"],
        input="\n".join(lines) + "\n",
        text=True,
        capture_output=True,
    )
    if core.returncode:
        raise ValueError(core.stderr)
    print(json.dumps(dict(core=json.loads(core.stdout), risk=outcomes), indent=2))


if __name__ == "__main__":
    main()
