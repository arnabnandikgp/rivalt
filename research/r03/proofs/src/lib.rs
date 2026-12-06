//! Proofs about release arithmetic used by the research overlay. No expected value uses the classifier.
#[cfg(kani)]
mod proofs {
    use rivalt_v03_core::{
        settlement::{classify_fee, external_cash},
        MAX_CASH,
    };

    #[kani::proof]
    fn classify_two_interleaved_fees() {
        let a = i128::from(kani::any::<u64>());
        let b = i128::from(kani::any::<u64>());
        let carry = kani::any::<u8>();
        kani::assume(a > 0 && b > 0 && a + b <= MAX_CASH && carry < 4);
        let (ins_a, pro_a, carry_a) = classify_fee(a, carry).unwrap();
        let (ins_b, pro_b, carry_b) = classify_fee(b, carry_a).unwrap();
        let one = classify_fee(a + b, carry).unwrap();
        assert_eq!(one, (ins_a + ins_b, pro_a + pro_b, carry_b));
        assert_eq!(4 * one.0 + i128::from(one.2), a + b + i128::from(carry));
        assert_eq!(one.0 + one.1, a + b);
        kani::cover!(
            carry == 3 && a == 1 && ins_a == 1,
            "next fill immediately earns the fourth quarter"
        );
        kani::cover!(
            a == 1 && b == 3 && carry == 0 && ins_b == 1,
            "separate shards cross the four-atom boundary"
        );
        kani::cover!(a + b == MAX_CASH, "maximum domain allocation");
    }

    #[kani::proof]
    fn envelope_preserves_external_spending() {
        let spendable = kani::any::<u64>();
        let active = kani::any::<u64>();
        let pending = kani::any::<u64>();
        let other = kani::any::<u64>();
        let amount = kani::any::<u64>();
        let withdraw = kani::any::<bool>();
        let total = u128::from(active) + u128::from(pending) + u128::from(other);
        kani::assume(spendable <= active && total <= MAX_CASH as u128);
        kani::assume(withdraw || total + u128::from(amount) <= MAX_CASH as u128);
        let vault = total as u64;
        let direct = external_cash(spendable, active, vault, amount, withdraw);
        let local = external_cash(spendable, active + pending, vault, amount, withdraw);
        assert_eq!(direct.is_ok(), local.is_ok());
        if let (Ok((cash, a, v)), Ok((owner, envelope, backing))) = (direct, local) {
            assert_eq!((owner, envelope, backing), (cash, a + pending, v));
            assert_eq!(backing, envelope + other);
        }
        kani::cover!(
            withdraw && pending > 0 && amount > spendable && local.is_err(),
            "pending fees cannot authorize withdrawal"
        );
        kani::cover!(
            !withdraw && pending > 0 && local.is_ok(),
            "deposit beside unmaterialized fees"
        );
        kani::cover!(
            withdraw && amount == spendable && spendable > 0 && local.is_ok(),
            "whole owner entitlement can exit"
        );
    }
}
