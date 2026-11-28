"""Wire regressions for exact fractional collections and recovery pass units."""
import unittest
from fractions import Fraction

from indexed_default_certificate import certificate, encode_rate_passes
from test_market_indexed_default import frozen


class CertificateWire(unittest.TestCase):
    def test_single_winner_witness_changes_only_above_sixteen_plans(self):
        positions = [[(-1, 0)], [(1, 16)]]
        sixteen = frozen([(1, [-16]), (0, [16])])
        self.assertEqual(certificate(sixteen, positions)['checkedPlans'], 16)
        with self.assertRaisesRegex(ValueError, "enumerated wire format"):
            certificate(sixteen, positions, full_charge_witness=True)
        seventeen = frozen([(1, [-17]), (0, [17])])
        full = certificate(seventeen, positions, framed=True, full_charge_witness=True)
        self.assertEqual((full['totalPlans'], full['enumeratedSelected'], full['checkedPlans'], full['selected']),
                         (17, 16, 2, 1))
        self.assertEqual((full['charges'], full['cash'], full['numerators']), ([16], [0, 1], [17, 1, 1, 1]))

    def test_protected_partial_recovery_cannot_use_a_full_charge_witness(self):
        # The BTC winner must still pay eight ETH-market atoms. At charge q,
        # its BTC receipts are 20*(20-q)/(40-q), at least eight only for q <= 6.
        book = frozen([(20, [-40, 0, 0]), (0, [20, -8, 0]), (0, [20, 0, 0]), (0, [0, 8, 0])])
        positions = [[(-1, 0), (0, 0), (0, 0)], [(1, 20), (0, 0), (0, 0)], [(0, 0)]*3, [(0, 0)]*3]
        full = certificate(book, positions)
        self.assertEqual((full['totalPlans'], full['protectedPlans'], full['charges'], full['cash']),
                         (21, 7, [6, 0, 0], [0, 0, 12, 8]))
        with self.assertRaisesRegex(ValueError, "do not attain protected recovery"):
            certificate(book, positions, full_charge_witness=True)
        partial = certificate(book, positions, partial_charge_witness=True)
        self.assertEqual(partial['numerators'], [2,1,2,2,0,6,17,10,17,17])
        self.assertEqual((partial['selected'], partial['checkedPlans'], partial['cash']), (1,2,[0,0,12,8]))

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
        idle = 5_000_000_000
        book = frozen([(1, [-5]), (0, [first]), (0, [5 - first]), (idle, [0])])
        large = certificate(book, [[(0, 0)]] * 4, framed=True)
        self.assertEqual((large["numerators"], large["cash"]), (proof["numerators"], [0, 0, 1, idle]))
        # A separate market commits funded collateral, so its actual payments need grid space.
        active = 1_900_000_000
        book = frozen([(1, [-5, 0]), (0, [first, 0]), (0, [5 - first, 0]),
                       (active, [0, -active]), (0, [0, active])])
        with self.assertRaisesRegex(ValueError, "booked u64 flow range"):
            certificate(book, [[(0, 0)] * 2] * 5, framed=True)

    def test_incompatible_grids_use_individually_representable_passes(self):
        self.assertEqual(encode_rate_passes([[65536, 1], [65537, 2]], False),
                         (0, [65536, 1, 65537, 2]))
        with self.assertRaises(ValueError):
            encode_rate_passes([[2**32, 1]], True)


if __name__ == "__main__":
    unittest.main()
