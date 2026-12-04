"""Off-chain discovery candidate. Input amounts share one exact internal unit."""
from dataclasses import dataclass


@dataclass(frozen=True)
class Leg:
    q: int
    basis: int
    checkpoint: int
    trading: int
    funding: int
    cash: int
    kind: str = "isolated"

    @property
    def z(self):
        return self.basis - self.trading - self.funding - self.checkpoint


class Buckets:
    """One market, generation, width and coordinate. Empty cells are removed."""
    def __init__(self, width):
        if width <= 0:
            raise ValueError("nonpositive tick width")
        self.width = width
        self.cells = {}
        self.flat_positive = 0
        self.flat_negative = 0

    def update(self, source, q, offset, insert):
        sign = 1 if insert else -1
        if not q:
            self.flat_positive += sign * max(-offset, 0)
            self.flat_negative += sign * max(offset, 0)
            return
        bucket = (q > 0, offset // (q * self.width))
        if insert and bucket not in self.cells:
            self.cells[bucket] = [0, 0, {}]
        cell = self.cells[bucket]
        if insert:
            if source in cell[2]:
                raise ValueError("duplicate source")
            cell[2][source] = (q, offset)
        else:
            if cell[2].pop(source) != (q, offset):
                raise ValueError("stale row")
        cell[0] += sign * q
        cell[1] += sign * offset
        if not cell[2]:
            del self.cells[bucket]

    def amounts(self, y):
        positive, negative = self.flat_positive, self.flat_negative
        exact_reads = 0
        for (long_side, tick), (q, offset, members) in self.cells.items():
            left, right = tick * self.width, (tick + 1) * self.width
            net = q * y - offset
            if (long_side and y >= right) or (not long_side and y <= left):
                positive += net
            elif (long_side and y <= left) or (not long_side and y >= right):
                negative -= net
            else:
                exact_reads += len(members)
                for size, z in members.values():
                    amount = size * y - z
                    positive += max(amount, 0)
                    negative += max(-amount, 0)
        return positive, negative, exact_reads


class Discovery:
    """Both coordinates use the same authoritative upstream row revision."""
    def __init__(self, width):
        self.claim = Buckets(width)
        self.equity = Buckets(width)
        self.rows = {}
        self.external = set()

    def update(self, source, prior, row):
        if self.rows.get(source) != prior:
            raise ValueError("stale input")
        if row and (row.cash < 0 or row.kind not in {"isolated","maker","cross","receipt","encumbered"}
                    or (row.q == 0 and (row.basis != 0 or row.checkpoint != 0))):
            raise ValueError("unsupported input")
        for value, insert in ((prior, False), (row, True)):
            if value is None:
                continue
            if value.kind not in {"isolated", "maker"}:
                if insert:
                    self.external.add(source)
                else:
                    self.external.remove(source)
                continue
            for index, offset in ((self.claim, value.z), (self.equity, value.z - value.cash)):
                index.update(source, value.q, offset, insert)
        if row is None:
            self.rows.pop(source, None)
        else:
            self.rows[source] = row

    def measure(self, price, funding_index):
        y = price - funding_index
        gross, losses, claim_reads = self.claim.amounts(y)
        _, deficit, risk_reads = self.equity.amounts(y)
        return dict(gross=gross, losses=losses, deficit=deficit, collectible=losses-deficit,
                    claim_boundary_reads=claim_reads, risk_boundary_reads=risk_reads,
                    excluded_sources=len(self.external))

    def verify_manifest(self, canonical):
        # An off-chain hint may order discovery, but cannot certify membership.
        # Include zero-face rows and separately processed non-isolated sources.
        return len(canonical) == len(self.rows) and len(set(canonical)) == len(canonical) and all(
            source in self.rows for source in canonical)


def oracle(rows, price, index):
    gross = losses = deficits = collectible = excluded = 0
    for r in rows:
        if r.kind not in {"isolated","maker"}:
            excluded += 1
            continue
        open_trading = r.q * price - r.basis
        due_funding = r.checkpoint - r.q * index
        signed = open_trading + due_funding + r.trading + r.funding
        gross += max(signed, 0)
        debt = max(-signed, 0)
        losses += debt
        collectible += min(debt, r.cash)
        deficits += max(0, debt-r.cash)
    return gross, losses, deficits, collectible, excluded


def compare(index, price, funding):
    result = index.measure(price, funding)
    fields = ("gross","losses","deficit","collectible","excluded_sources")
    assert tuple(result[k] for k in fields) == oracle(index.rows.values(), price, funding)
    return result
