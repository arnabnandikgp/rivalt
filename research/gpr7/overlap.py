"""Host follow-up. Compare eager vs delayed projections at a second event."""

from copy import deepcopy
from fractions import Fraction as Q
import json
from book import expected, Leg, Market


def event(count):
    results = []

    def replay(cash, legs, reserve, fees, vault, insurance, draw):
        # Fork from the native-equivalent history right before the second fall.
        # Keep the funded award for the flat holder until their own request.
        n = count * 3 // 4
        assert draw == n // 3 and insurance > 0
        assert reserve == 24 * (count - n) + 3
        down = Market(55)

        def shortfall(p, c):
            return {i: -a.claim(down) - c[i] for i, a in p.items() if a.claim(down) + c[i] < 0}

        # An observation of R alone is insufficient to finalize the second event.
        bad = shortfall(legs, cash)
        assert len(bad) == n + 1 and bad["R"] == 3 * n and bad[0] == 44
        # Independent directed variant. Long owners voluntarily add actual cash
        # at 88 before the crash. No old award backs those deposits.
        for lazy in (False, True):
            c = cash.copy()
            rows = deepcopy(legs)
            bank = vault
            for i in range(n):
                deposit = 60 if i == 0 else 20
                c[i] += deposit
                bank += deposit
            c["receiver2"] = 35 * n
            rows["receiver2"] = Leg()
            bank += 35 * n
            assert shortfall(rows, c) == {"R": 3 * n}
            assert sum(c.values()) + fees + reserve == bank
            assert not any(x.lots == -n for x in rows.values())
            old = {k: x.trading for k, x in rows.items() if x.trading}
            assert sum(old.values()) == reserve
            # Reconstruct untouched short accounts from pre-G1 state in the
            # delayed path. The same source owns the prior impairment.
            if lazy:
                for i in range(n, count):
                    raw = Leg(-1, 120)
                    assert raw.claim(Market(88)) == 32
                    rows[i] = raw
                del old
                old = {"C": 3}
                for i in reversed(range(n, count)):
                    raw = rows[i]
                    historical = raw.claim(Market(88))
                    old[i] = historical * Q(3, 4)
                    rows[i] = Leg(-1, 88, trading=old[i])
                    assert rows[i].claim(down) == raw.claim(down) - (historical - old[i])
            collected = 0
            gain = {}
            deficit = {}
            for k, a in rows.items():
                prior = old.get(k, 0)
                net = a.claim(down) - prior
                paid = min(c[k], max(0, -net))
                c[k] -= paid
                collected += paid
                if net + paid > 0:
                    gain[k] = net + paid
                if net + paid < 0:
                    deficit[k] = -net - paid
            assert deficit == {"R": 3 * n}
            assert sum(gain.values()) == collected + 3 * n
            assert 20 * 35 > 55
            # Previous gross draw exhausted the epoch. Use a different funded
            # receiver and the fresh pool only. No numerical policy for dust.
            new = {k: Q(x * collected, sum(gain.values())) for k, x in gain.items()}
            assert sum(new.values()) == collected and "C" not in new
            journal = {
                "draw": 0,
                "default": -deficit["R"],
                "impairment": sum(gain[k] - new[k] for k in gain),
            }
            for k, a in rows.items():
                if a.lots:
                    a.entry = Q(55)
                a.trading = old.get(k, 0) + new.get(k, 0)
            rows["R"].fill(-n, 55, 0)
            rows["receiver2"].fill(n, 55, 0)

            def audit(mark):
                assert sum(a.lots for a in rows.values()) == 0
                assert sum(c.values()) + fees + sum(new.values()) + sum(old.values()) == bank
                assert sum(a.claim(mark) for a in rows.values()) + sum(journal.values()) == sum(
                    new.values()
                ) + sum(old.values())
                assert all(a.trading == old.get(k, 0) + new.get(k, 0) for k, a in rows.items())

            audit(down)
            assert all(
                20 * (a.claim(down) + c[k]) > 55 * abs(a.lots) for k, a in rows.items() if a.lots
            )
            assert all(old[i] == 24 and new[i] > 0 for i in range(n, count))
            assert old["C"] == 3 and rows["C"].lots == 0
            c["C"] += old.pop("C")
            rows["C"].trading = 0
            audit(down)
            audit(Market(96, index=1))
            results.append(
                (
                    c,
                    rows,
                    old,
                    new,
                    dict(
                        count=count,
                        observed_insolvent=len(bad),
                        conditional_deposits=20 * n + 40,
                        receiver_cash=35 * n,
                        prior_locked=int(sum(old.values())),
                        other_insurance=int(insurance),
                        available=0,
                        deficit=int(deficit["R"]),
                        face=int(sum(gain.values())),
                        budget=int(collected),
                        second_per_old_short=str(new[n]),
                        shared_sources=len(set(old) & set(new)),
                    ),
                )
            )

    expected(count, replay)
    assert len(results) == 2 and results[0] == results[1]
    return results[0][-1]


if __name__ == "__main__":
    print(json.dumps([event(n) for n in (500, 1500)], sort_keys=True, indent=2))
