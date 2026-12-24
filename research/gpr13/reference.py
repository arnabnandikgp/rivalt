"""Independent average-entry replay from economic inputs. No imported bank arithmetic."""

from collections import defaultdict
from dataclasses import dataclass
import hashlib
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "tests/reference"))
from ledger import Leg, Market

U = 10**12
M = U // 1000
SIZES = (500, 1500, 5000, 10000)
CASES = [(n, x) for n in SIZES for x in (0, 1, n // 100, n // 20, n // 4, n // 2, n)]
SUMS = "gross gap collected need_long need_short eligible_long eligible_short orders awards newly_locked reduced_long reduced_short net cash_after count budget draw carry free".split()
BALANCES = "vault cash reserves insurance allowance fees dust".split()


@dataclass
class Position:
    owner: int
    leg: Leg
    cash: int
    rights: int
    kind: int
    locked: int = 0


def opening(n, varied):
    rows = []
    for k in range(n // 2):
        complex_pair = k < varied // 2
        size, entry, checkpoint, trading, funding = 1, 100 * U, 0, 0, 0
        kind = shared = old = a = b = 0
        if complex_pair:
            size = 0 if k % 17 == 16 else 1 << (k % 3)
            entry = (96000 + k * 137 % 8000) * M if size else 0
            checkpoint = (k * 17 % 1000 - 500) * M if size else 0
            trading = (k * 41 % 3000 - 1500 if size else -4000) * M
            funding = (k * 59 % 2000 - 1000) * M if size else 0
            if k > 2 and size:
                kind = 2 if k % 13 == 0 else int(k % 19 == 0)
            shared = 4 * int(k % 6 == 0 and k + 1 < varied // 2)
            old, a, b = k * 359 % 5000 * M, k * 97 % 1000 * M, k * 61 % 1000 * M
        margin = 210 if kind else 58 if k % 4 == 3 else 12
        cash = (size * margin if size else 30) * U + int(2 * k < varied) * U
        long = Leg(size, entry, checkpoint, trading, funding)
        short = Leg(-size, entry, checkpoint, -trading, -funding)
        key = 2 * k + 1
        if k and rows[-1].kind == 4:
            key -= 2
        rows.extend(
            [
                Position(2 * k, long, cash + a, 0, kind),
                Position(key, short, max(1, size) * 120 * U + b, old, shared),
            ]
        )
    return rows


def digest(rows, projected):
    # Byte-for-byte comparison includes padding, fractional amounts and surviving locks.
    h = hashlib.sha256()
    for start in range(0, len(rows), 40):
        data = bytearray(9600 - 256)
        for i, s in enumerate(rows[start : start + 40]):
            x = s.leg
            items = [
                x.lots,
                x.lots * x.entry,
                x.trading,
                x.funding,
                x.lots * x.checkpoint,
                s.cash,
                s.rights,
                s.kind,
                0,
            ]
            if projected:
                items.extend([x.lots, s.cash, s.rights, s.locked, s.locked])
            for j, v in enumerate(items):
                assert int(v) == v
                offset = i * 224 + j * 16
                data[offset : offset + 16] = int(v).to_bytes(16, "little", signed=True)
        h.update(data)
    return h.hexdigest()


def replay(n, varied):
    rows = opening(n, varied)
    hashes = [digest(rows, False)]
    vault = sum(s.cash + s.rights for s in rows) + 11 * U
    insurance, allowance, dust = 11 * U, 7 * U, 0
    # Placement, replacement, cancellation and expiry return both reservations to zero.
    # Two deposits, a release to free margin and a matched voluntary reduction.
    rows[1].cash -= U
    free = U
    for i in (0, (n - 1) // 40 * 40 + 2):
        rows[i].cash += U
        vault += U
    for s in rows[:2]:
        assert abs(s.leg.lots) == 1
        s.leg.fill(-s.leg.lots, 70 * U, U)
    stages = []
    for epoch, (price, rate, peer) in enumerate(
        [(70 * U, U, 2 * U), (24 * U, -U // 2, 3 * U)], 1
    ):
        m = Market(price, index=rate)
        needs = {1: [], -1: []}
        offers = {1: [], -1: []}
        faces = []
        old_lots = []
        owners = defaultdict(list)
        claims = []
        before = sum(s.rights for s in rows)
        deficit = collected = 0
        for i, s in enumerate(rows):
            leg = s.leg
            owners[s.owner].append(i)
            q = leg.lots
            old_lots.append(abs(q))
            claims.append(leg.claim(m))
            leg.realize_funding(rate)
            # Settle payable funding from this scope first. Compute net remaining face.
            debit = min(s.cash, max(0, -leg.funding))
            net = leg.claim(m) + debit
            charge = min(s.cash - debit, max(0, -net))
            missing = max(0, -net - charge)
            gain = max(net, 0)
            faces.append(gain)
            deficit += missing
            collected += charge + debit
            equity = s.cash + claims[-1]
            if s.kind in (1, 2):
                assert not missing
                if s.kind == 2:
                    assert 20 * (equity + peer) > abs(q) * price + 100 * U + peer
            if q:
                side = 1 if q > 0 else -1
                if missing:
                    needs[side].append(i)
                elif (
                    s.kind in (0, 4)
                    and leg.open_pnl(price) >= 0
                    and 20 * equity > abs(q) * price
                ):
                    offers[side].append(i)
            s.cash -= charge + debit
        assert sum(claims) == 0 and sum(s.leg.lots for s in rows) == 0
        gross = sum(faces)
        assert gross == deficit + collected
        draw = min(insurance, allowance, deficit)
        insurance -= draw
        allowance -= draw
        budget = draw + collected
        assert 0 < budget < gross

        # Walk actual pairs in age order, independent of the bank page-prefix method.
        def lots(indices):
            return sum(old_lots[i] for i in indices)

        forced = partial = 0
        for side in (1, -1):
            candidates = iter(offers[-side])
            opposite = None
            for i in needs[side]:
                target = rows[i].leg
                while target.lots:
                    if opposite is None or not opposite.lots:
                        opposite = rows[next(candidates)].leg
                        forced += 1
                    amount = min(abs(target.lots), abs(opposite.lots))
                    target.fill(-side * amount, price, rate)
                    opposite.fill(side * amount, price, rate)
            partial += int(opposite is not None and opposite.lots != 0)
        assert sum(s.leg.lots for s in rows) == 0
        assert all(s.leg.claim(m) == claims[i] for i, s in enumerate(rows))
        awards = new_locked = carry = unlocked_old = 0
        cleared = []
        for i, s in enumerate(rows):
            left = abs(s.leg.lots)
            other = 100 * U + peer if s.kind == 2 else 0
            if left or other:
                assert 20 * s.cash > left * price + other
            q = old_lots[i]
            cleared.append(faces[i] * (q - left) // q if q else faces[i])
            s.leg = Leg(s.leg.lots, price if left else 0, rate if left else 0)

        def entitlement(face):
            return face * budget // gross

        for owner, children in owners.items():
            account = rows[owner]
            if all(not rows[i].leg.lots for i in children):
                unlocked_old += account.locked
                account.locked = 0
            exact = entitlement(sum(faces[i] for i in children))
            liquid = entitlement(sum(cleared[i] for i in children))
            assert 0 <= liquid <= exact
            carry += exact - sum(entitlement(faces[i]) for i in children)
            account.rights += exact
            account.locked += exact - liquid
            new_locked += exact - liquid
            awards += exact
        remainder = budget - awards
        assert 0 <= remainder < sum(v > 0 for v in faces)
        dust += remainder
        assert draw - deficit + (gross - awards) - remainder == 0
        cash = sum(s.cash for s in rows)
        rights = sum(s.rights for s in rows)
        assert rights == before + awards
        assert all(
            0 <= s.locked <= s.rights and s.cash >= 0 and not s.leg.claim(m)
            for s in rows
        )
        assert vault == cash + rights + insurance + dust + free
        stages.append(
            dict(
                zip(
                    BALANCES + SUMS,
                    [
                        vault,
                        cash,
                        rights,
                        insurance,
                        allowance,
                        0,
                        dust,
                        gross,
                        deficit,
                        collected,
                        lots(needs[1]),
                        lots(needs[-1]),
                        lots(offers[1]),
                        lots(offers[-1]),
                        0,
                        awards,
                        new_locked,
                        lots(needs[-1]),
                        lots(needs[1]),
                        0,
                        cash,
                        n,
                        budget,
                        draw,
                        carry,
                        free,
                    ],
                    strict=True,
                )
            )
        )
        stages[-1].update(
            forced=forced,
            partial=partial,
            old_unlocked=unlocked_old,
            locked=sum(s.locked for s in rows),
            owners=len(owners),
            distressed=sum(map(len, needs.values())),
        )
        hashes.append(digest(rows, True))
    return hashes, stages
