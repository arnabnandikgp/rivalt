"""Independent per-lot checks of the maker quote interface."""
import itertools
import unittest
from dataclasses import replace

from maker_curve_reference import Curve, MAX_DEPTH, MAX_POSITION, Region, capacity, quote


def walk_quote(curve, anchor, side, lots, inventory, consumed):
    """Independent per-lot evaluator: does not use prefix/potential/quote."""
    regions = curve.asks if side == 0 else curve.bids
    prices = []
    for index in range(lots):
        start = 0
        for region in regions:
            if consumed + index < region.end:
                spread = region.offset + region.slope * (consumed + index - start)
                break
            start = region.end
        else:
            raise ValueError("depth")
        current = inventory - index if side == 0 else inventory + index
        next_inventory = current - 1 if side == 0 else current + 1
        before, after = abs(current - curve.target), abs(next_inventory - curve.target)
        skew = (min(before, after) // curve.step) * curve.tick
        if after < before:
            skew = -skew
        prices.append(anchor + spread + skew if side == 0 else anchor - spread - skew)
    return sum(prices), prices


class PricingContract(unittest.TestCase):
    def setUp(self):
        self.curve = Curve((Region(3, 2, 1), Region(8, 8, 0)),
                           (Region(3, 3, 2), Region(8, 12, 0)), step=2, tick=2)

    def test_literal_golden_vectors(self):
        cases = [(0, 3, 0, 0, 317), (0, 4, 0, 0, 431),
                 (1, 3, 0, 0, 289), (0, 3, 3, 0, 313),
                 (1, 3, -3, 0, 293), (0, 1, -3, 3, 114)]
        for side, lots, inventory, consumed, expected in cases:
            with self.subTest(case=(side, lots, inventory, consumed)):
                self.assertEqual(quote(self.curve, 100, side, lots, inventory, consumed), expected)
                self.assertEqual(walk_quote(self.curve, 100, side, lots, inventory, consumed)[0], expected)

    def test_independent_lot_walk_at_all_small_boundaries(self):
        for side, inventory, consumed in itertools.product((0, 1), range(-8, 9), range(8)):
            for lots in range(1, 9 - consumed):
                walked, prices = walk_quote(self.curve, 100, side, lots, inventory, consumed)
                self.assertEqual(quote(self.curve, 100, side, lots, inventory, consumed), walked)
                self.assertEqual(prices, sorted(prices, reverse=bool(side)))

    def test_fragmented_fills_telescope_across_regions_and_inventory_zero(self):
        for side, inventory in itertools.product((0, 1), range(-8, 9)):
            for total in range(2, 9):
                for first in range(1, total):
                    after = inventory + (first if side else -first)
                    split = quote(self.curve, 100, side, first, inventory, 0)
                    split += quote(self.curve, 100, side, total - first, after, first)
                    self.assertEqual(split, quote(self.curve, 100, side, total, inventory, 0))

    def test_round_trip_cannot_extract_inventory_skew(self):
        for inventory, lots in itertools.product(range(-8, 9), range(1, 9)):
            bought = quote(self.curve, 100, 0, lots, inventory, 0)
            sold = quote(self.curve, 100, 1, lots, inventory - lots, 0)
            self.assertGreaterEqual(bought - sold, 0)

    def test_curves_reject_bad_regions_and_limits(self):
        for regions in ((Region(0, 0, 0),), (Region(MAX_DEPTH + 1, 0, 0),),
                        (Region(3, 10, 1), Region(5, 11, 0)),
                        (Region(2, 0, 1001),), (Region(2, 1_000_000, 1),),
                        tuple(Region(index + 1, index, 0) for index in range(9))):
            with self.assertRaises(ValueError):
                Curve(regions, ())
        for kwargs in ({"step": 0}, {"tick": 1001}, {"target": MAX_POSITION + 1}):
            with self.assertRaises(ValueError):
                replace(self.curve, **kwargs)

    def test_nonpositive_and_overflowing_marginal_prices_reject(self):
        with self.assertRaises(ValueError):
            quote(self.curve, 2, 1, 1, 0, 0)
        with self.assertRaises(ValueError):
            quote(self.curve, 1_000_000, 0, 1, 0, 0)
        with self.assertRaises(ValueError):
            quote(self.curve, 100, 0, 0, 0, 0)

    def test_capacity_one_sided_reduce_only_and_consumption(self):
        curve = replace(self.curve, bids=(), short_cap=2, long_cap=4)
        self.assertEqual(capacity(curve, 1, 0, 0), 0)
        self.assertEqual(capacity(curve, 0, -1, 0), 1)
        self.assertEqual(capacity(curve, 0, 0, 8), 0)
        self.assertEqual(capacity(replace(curve, reduce_only=True), 0, 3, 0), 3)
        self.assertEqual(capacity(replace(curve, reduce_only=True), 0, -1, 0), 0)
        # Shape replacement is allowed to shorten depth below existing consumption.
        short = replace(self.curve, asks=(Region(2, 3, 0),))
        self.assertEqual(capacity(short, 0, 0, 7), 0)

    def test_maximum_legal_arithmetic_is_bounded(self):
        curve = Curve((Region(MAX_DEPTH, 0, 0),), (Region(MAX_DEPTH, 0, 0),),
                      step=1, tick=0)
        self.assertEqual(quote(curve, 1_000_000, 0, 4096, MAX_POSITION, 0), 4_096_000_000)
        # Huge potential itself fits i128; invalid resulting prices still reject.
        with self.assertRaises(ValueError):
            quote(replace(curve, tick=1000, target=-MAX_POSITION),
                  1_000_000, 0, 4096, MAX_POSITION, 0)
