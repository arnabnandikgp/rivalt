//! Bounded algebra for the experimental source split and pooled lock.
//! No account parsing or proof of liveness here.

#[kani::proof]
fn exclusive_reserve_moves_once() {
    let cold = u16::from(kani::any::<u8>());
    let hot = u16::from(kani::any::<u8>());
    let next = u16::from(kani::any::<u8>());
    let mut assigned = 0;
    let mut available = [hot, next];
    let mut paid = 0;
    let mut waiting = cold;
    for _ in 0..4 {
        let event = usize::from(kani::any::<bool>());
        if kani::any::<bool>() {
            if kani::any::<bool>() {
                assigned += available[event];
                available[event] = 0;
            } else if available == [0, 0] {
                paid += assigned;
                assigned = 0;
            } else {
                paid += waiting;
                waiting = 0;
            }
        }
        assert_eq!(
            paid + assigned + waiting + available[0] + available[1],
            cold + hot + next
        );
    }
    kani::cover!(cold > 0 && hot > 0 && next > 0 && paid == cold + hot + next);
    kani::cover!(cold > 0 && hot > 0 && next > 0 && paid == cold && assigned == hot + next);
}

#[kani::proof]
fn merged_lock() {
    // Cross multiplication against the two rational tranches, no
    // requirement for either individual tranche to be integral.
    let a = u16::from(kani::any::<u8>());
    let b = u16::from(kani::any::<u8>());
    let q = u16::from(kani::any::<u8>() % 8 + 1);
    let left = u16::from(kani::any::<u8>() % 9);
    kani::assume(left <= q);
    let remaining = (a + b) * left;
    kani::assume(remaining % q == 0);
    let lock = remaining / q;
    assert_eq!(lock * q, a * left + b * left);
    assert!(lock <= a + b);
    kani::cover!(q == 4 && left == 1 && lock == 3 && a == 3 && b == 9);
    kani::cover!(a > 0 && b > 0 && left == 0 && lock == 0);
}

#[kani::proof]
fn short_member() {
    let price = i32::from(kani::any::<u8>());
    let lots = if kani::any::<bool>() { 1 } else { 2 };
    let entry_value = 2 * i32::from(kani::any::<u8>());
    let cash = i32::from(kani::any::<u8>());
    kani::assume(price > 0 && price <= 88 && price % 2 == 0);
    kani::assume(entry_value >= lots * 100 && entry_value + cash < lots * 180);
    let old_w = -entry_value - cash;
    let face = -lots * price - old_w - cash;
    let gain = face / 2;
    let w = -lots * price - cash - gain;
    assert!(gain * 20 > lots * price);
    assert!(w <= -lots * price && w >= old_w);
    assert_eq!(w, old_w + gain);
    assert_eq!(face, gain * 2);
    kani::cover!(price == 88 && lots == 2 && cash == 41 && gain == 34);
}
