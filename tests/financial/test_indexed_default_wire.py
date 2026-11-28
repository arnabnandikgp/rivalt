"""Wire regressions for exact fractional collections and recovery pass units."""
import unittest
from fractions import Fraction

from indexed_default_certificate import certificate, encode_rate_passes
from test_market_indexed_default import frozen


class CertificateWire(unittest.TestCase):
    def test_whole_rates_can_require_half_atom_collections(self):
        book = frozen([(1, [-1, -1, 1, 0]), (1, [-1, -1, 1, 0]), (0, [2, 2, 0, 0]),
                       (2, [0, 0, -2, 0]), (0, [0, 0, 0, -1]), (0, [0, 0, 0, 1])])
        proof = certificate(book, [[(0, 0)] * 4 for _ in book["rows"]])
        self.assertEqual((proof["denominator"], proof["numerators"], proof["cash"]),
                         (2, [2, 2, 2, 0], [0, 0, 4, 0, 0, 0]))

    def test_receipt_grid_preserves_distinct_fractional_creditors(self):
        book = frozen([(1, [-2]), (0, [Fraction(1, 2)]), (0, [Fraction(3, 2)])])
        proof = certificate(book, [[(0, 0)]] * 3, framed=True)
        self.assertEqual((proof["denominator"], proof["numerators"], proof["cash"]),
                         (0, [0, 4, 4, 0], [0, 0, 1]))

    def test_one_billionth_claim_can_require_a_five_billion_payment_grid(self):
        first = Fraction(1_000_000_001, 10**9)
        # Collecting one atom against five pays each creditor one fifth of its claim.
        self.assertEqual((first / 5).denominator, 5_000_000_000)
        book = frozen([(1, [-5]), (0, [first]), (0, [5 - first])])
        proof = certificate(book, [[(0, 0)]] * 3, framed=True)
        self.assertEqual((proof["denominator"], proof["numerators"], proof["cash"]),
                         (0, [0, 0, 705_032_704, 1, 705_032_704, 1], [0, 0, 1]))
        # An idle funded member participates in the same frozen flow graph.
        book = frozen([(1, [-5]), (0, [first]), (0, [5 - first]), (4_000_000_000, [0])])
        with self.assertRaisesRegex(ValueError, "booked u64 flow range"):
            certificate(book, [[(0, 0)]] * 4, framed=True)

    def test_incompatible_grids_use_individually_representable_passes(self):
        self.assertEqual(encode_rate_passes([[65536, 1], [65537, 2]], False),
                         (0, [65536, 1, 65537, 2]))
        with self.assertRaises(ValueError):
            encode_rate_passes([[2**32, 1]], True)


if __name__ == "__main__":
    unittest.main()
