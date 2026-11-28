"""An asymmetric book has two distinct, protected maximal-recovery allocations."""
import unittest
from fractions import Fraction
from indexed_default_certificate import competing_certificate
from test_joint_market_ties import mirror_book
from test_market_indexed_default import candidate, expected, frozen


def asymmetric_book(multi_lot_winner=False):
    reference, legs = mirror_book()
    # BTC's flat winner also owns a SOL claim backed by a separate funded SOL debtor.
    rows = [(a.cash, [*a.claims, 2 if member == 6 else 0])
            for member, a in enumerate(reference.accounts)] + [(2, [0, 0, -2])]
    book = frozen(rows, reserves=[1, 1, 0])
    positions = [[(leg.lots[i], leg.unpaid_gains[i], 100 - leg.entries[i] if leg.lots[i] > 0 else 0)
                  if i < len(leg.lots) else (0, 0, 0) for leg in legs] + [(0, 0, 0)] for i in range(9)]
    if multi_lot_winner:
        positions[2][0] = (3, 3, 1)
        positions[0][0] = (-4, 0, 0)
    return book, positions


def reserve_tie_book():
    original, _ = mirror_book()
    debt = Fraction(17, 2)
    rows = [(account.cash, [*account.claims, -debt if index == 6 else 0])
            for index, account in enumerate(original.accounts)]
    _, positions = asymmetric_book()
    return frozen([*rows, (0, [0, 0, debt])], reserves=[1, 1, 1]), positions


class FrozenMarketPriorityTests(unittest.TestCase):
    def test_frozen_market_order_resolves_only_the_two_protected_finalists(self):
        book, positions = asymmetric_book()
        for episode, selected, wallets in [(1, 15, [0,0,1,0,0,0,9,8,0]), (2, 12, [0,0,0,1,0,0,10,7,0])]:
            proof = competing_certificate(book, positions, [(0,0,[2,4]),(1,1,[3,5])],
                                          bytes(32), episode, list(range(100,109)))
            self.assertEqual((proof['totalPlans'], proof['protectedPlans']), (100, 70))
            self.assertEqual((proof['selected'], proof['cash']), (selected, wallets))
            self.assertEqual((proof['charges'], proof['spent']), ([3,3,0], [1,1,0]))
            self.assertEqual(sum(sum(m['lots']) for m in proof['splits']), 3)

    def test_fewer_forced_lots_in_eth_and_equal_lots_in_btc_wins_in_both_episodes(self):
        book, positions = asymmetric_book(True)
        for episode in (1,2):
            proof = competing_certificate(book, positions, [(0,0,[2,4]),(1,1,[3,5])], bytes(32), episode)
            self.assertEqual((proof['totalPlans'],proof['protectedPlans']), (100,70))
            self.assertEqual((proof['selected'],proof['spent'],proof['cash'][6:8]), (15,[1,1,0],[9,8]))
            self.assertEqual([sum(m['lots']) for m in proof['splits']], [3,1])

    def test_matching_books_keep_member_priority_with_unequal_retained_fees(self):
        original, legs = mirror_book()
        peers = [1, 0, 3, 2, 5, 4, 7, 6]
        groups = [(0, 0, [2, 4]), (1, 1, [3, 5])]
        positions = [[(leg.lots[i], leg.unpaid_gains[i], 100 - leg.entries[i] if leg.lots[i] > 0 else 0)
                      for leg in legs] + [(0, 0, 0)] for i in range(8)]
        for fees in ([3, 3, 0], [4, 3, 0], [3, 4, 0]):
            book = frozen([(a.cash, [*a.claims, 0]) for a in original.accounts], reserves=[1, 1, 0], fees=fees)
            proof = competing_certificate(book, positions, groups, bytes([3])*32, reflection=peers)
            self.assertEqual((proof['selected'], proof['charges'], proof['spent']), (140, [3, 3, 0], [1, 1, 0]))
            self.assertEqual(proof['numerators'][:9], [13 | (18 << 16), *peers])
            self.assertEqual(proof['cash'], [0, 0, 0, 1, 0, 0, 8, 7])
        with self.assertRaises(AssertionError):
            competing_certificate(book, positions, groups, bytes([3])*32, reflection=list(range(8)))

    def test_a_foreign_creditor_can_gain_from_an_extra_insurance_atom(self):
        book, positions = reserve_tie_book()
        groups = [(0, 0, [2, 4]), (1, 1, [3, 5])]
        baseline = expected(book)
        self.assertEqual((baseline['spent'], baseline['rows'][-1]['cash']), (['1', '1', '1'], '7'))
        for split, used, foreign_cash in [((2, 1, 3, 0), '0', '7'), ((3, 0, 2, 1), '1', '9')]:
            actions = []
            for market, debtor, winners in groups:
                charges = [dict(debtor=book['roster'][debtor], winner=book['roster'][winner], charge=amount)
                           for winner, amount in zip(winners, split[2*market:2*market+2]) if amount]
                actions.append(dict(market=book['market_roster'][market], charges=charges))
            outcome = candidate(book, actions)
            self.assertEqual(outcome['recovery'], ['3', '3', '0'])
            self.assertEqual(outcome['settlement']['spent'], ['1', '1', used])
            self.assertEqual(outcome['settlement']['rows'][-1]['cash'], foreign_cash)
        for episode in (1, 2):
            proof = competing_certificate(book, positions, groups, bytes(32), episode)
            self.assertEqual((proof['totalPlans'], proof['protectedPlans']), (100, 70))
            self.assertEqual((proof['selected'], proof['spent'], proof['cash'][-1]), (15, [1, 1, 0], 7))

    def test_an_unused_third_market_cannot_override_an_existing_market_symmetry(self):
        book, positions = asymmetric_book()
        book['rows'][6]['claims'][2] = '0'
        book['rows'][8]['claims'][2] = '0'
        with self.assertRaises(AssertionError):
            competing_certificate(book, positions, [(0,0,[2,4]),(1,1,[3,5])], bytes(32))


if __name__ == '__main__':
    unittest.main()
