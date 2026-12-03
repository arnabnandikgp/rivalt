"""Independent cumulative maker curve in whole quote atoms."""
from dataclasses import dataclass

MAX_POSITION = 100_000_000
MAX_DEPTH = MAX_POSITION
MAX_ROUTE = MAX_POSITION
MAX_PRICE = 1_000_000


def bounded(value: int, low: int, high: int) -> int:
    if not low <= value <= high:
        raise ValueError("bound")
    return value


@dataclass(frozen=True)
class Region:
    end: int
    offset: int
    slope: int


@dataclass(frozen=True)
class Curve:
    bids: tuple[Region, ...]
    asks: tuple[Region, ...]
    target: int = 0
    step: int = 64
    tick: int = 4
    long_cap: int = MAX_POSITION
    short_cap: int = MAX_POSITION
    reduce_only: bool = False

    def __post_init__(self):
        bounded(self.target, -MAX_POSITION, MAX_POSITION)
        bounded(self.step, 1, MAX_POSITION)
        bounded(self.tick, 0, 1000)
        bounded(self.long_cap, 0, MAX_POSITION)
        bounded(self.short_cap, 0, MAX_POSITION)
        if not self.bids and not self.asks:
            raise ValueError("empty curve")
        for regions in (self.bids, self.asks):
            bounded(len(regions), 0, 8)
            start, previous = 0, 0
            for region in regions:
                bounded(region.end, start + 1, MAX_DEPTH)
                bounded(region.offset, previous, MAX_PRICE)
                bounded(region.slope, 0, 1000)
                previous = region.offset + (region.end - start - 1) * region.slope
                bounded(previous, 0, MAX_PRICE)
                start = region.end


def prefix(regions: tuple[Region, ...], quantity: int) -> int:
    bounded(quantity, 0, regions[-1].end if regions else 0)
    start, total = 0, 0
    for region in regions:
        width = max(0, min(quantity, region.end) - start)
        total += width * region.offset + region.slope * width * (width - 1) // 2
        start = region.end
    return total


def potential(curve: Curve, inventory: int) -> int:
    distance = abs(inventory - curve.target)
    quotient, remainder = divmod(distance, curve.step)
    return curve.tick * (curve.step * quotient * (quotient - 1) // 2 + quotient * remainder)


def capacity(curve: Curve, side: int, inventory: int, consumed: int) -> int:
    bounded(side, 0, 1)  # 0 taker buy, 1 taker sell
    bounded(inventory, -MAX_POSITION, MAX_POSITION)
    bounded(consumed, 0, MAX_DEPTH)
    regions = curve.asks if side == 0 else curve.bids
    remaining = max(0, (regions[-1].end if regions else 0) - consumed)
    directional = inventory + curve.short_cap if side == 0 else curve.long_cap - inventory
    if curve.reduce_only:
        directional = min(directional, max(0, inventory if side == 0 else -inventory))
    return max(0, min(remaining, directional))


def quote(curve: Curve, anchor: int, side: int, lots: int, inventory: int, consumed: int) -> int:
    bounded(anchor, 1, MAX_PRICE)
    bounded(lots, 1, capacity(curve, side, inventory, consumed))
    direction = -1 if side == 0 else 1
    regions = curve.asks if side == 0 else curve.bids
    offset = prefix(regions, consumed + lots) - prefix(regions, consumed)
    skew = potential(curve, inventory + direction * lots) - potential(curve, inventory)
    gross = anchor * lots + (-direction) * (offset + skew)
    # Convex costs imply ordered marginal prices: endpoints suffice for bounds.
    def marginal(index):
        before = inventory + direction * index
        spread = prefix(regions, consumed + index + 1) - prefix(regions, consumed + index)
        change = potential(curve, before + direction) - potential(curve, before)
        return anchor + (-direction) * (spread + change)
    bounded(marginal(0), 1, MAX_PRICE)
    bounded(marginal(lots - 1), 1, MAX_PRICE)
    return bounded(gross, lots, lots * MAX_PRICE)
