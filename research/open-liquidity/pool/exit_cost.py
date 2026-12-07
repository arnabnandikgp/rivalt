"""Two equal LPs, no fresh entrants, one redemption that requires a real unwind."""
from fractions import Fraction

def allocate_cost(principal, shares, requested, cost, charge_to_request):
    assert 0 < requested < shares and 0 <= cost <= principal
    redeemed_gross = Fraction(principal * requested, shares)
    payment = redeemed_gross - cost if charge_to_request else Fraction((principal - cost) * requested, shares)
    remaining = principal - cost - payment
    assert remaining + payment + cost == principal
    return payment, remaining

if __name__ == "__main__":
    for charge in (False, True):
        result = allocate_cost(100, 2, 1, 4, charge)
        assert result == ((46, 50) if charge else (48, 48))
        print(("request-specific" if charge else "common checkpoint"), *result)
    # A single small request still needs the whole committed lane to flatten.
    assert allocate_cost(100, 100, 1, 4, False) == (Fraction(24, 25), Fraction(2376, 25))
