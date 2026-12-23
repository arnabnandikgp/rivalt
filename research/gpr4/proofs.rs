//! Bounded algebraic checks of two reductions, independent of account parsing.
//! Amounts here are whole units. The operational code separately checks
//! representability, account identity, generations, inventory and authority.

#[kani::proof]
fn two_cutoffs() {
    let first = u16::from(kani::any::<u8>());
    let second = u16::from(kani::any::<u8>());
    let mut left = [first, second];
    let mut consumed = [false; 2];
    let mut paid = 0u16;
    for _ in 0..4 {
        let owner = usize::from(kani::any::<bool>());
        let supplied = usize::from(kani::any::<bool>());
        let authorized = kani::any::<bool>();
        let late_failure = kani::any::<bool>();
        let deferred = left[1 - owner];
        if owner == supplied && authorized && !consumed[owner] && !late_failure {
            paid += left[owner];
            left[owner] = 0;
            consumed[owner] = true;
        }
        assert_eq!(deferred, left[1 - owner]);
        assert_eq!(paid + left[0] + left[1], first + second);
    }
    kani::cover!(paid > 0 && first > 0 && second > 0 && consumed == [true, false]);
    kani::cover!(paid > 0 && first > 0 && second > 0 && consumed == [true, true]);
}

#[kani::proof]
fn band_sum() {
    // Two distinct entry prices, no assumption that collateral is identical.
    // Half recovery, even positive open gains, P <= 100, maintenance 5%.
    let price = i32::from(kani::any::<u8>() % 100 + 1);
    let a = i32::from(kani::any::<u8>());
    let b = i32::from(kani::any::<u8>());
    let x = i32::from(kani::any::<u8>());
    let y = i32::from(kani::any::<u8>());
    kani::assume(a > price && b > price && (a - price) % 2 == 0 && (b - price) % 2 == 0);
    let floor = (a.min(b) - price) / 2;
    kani::assume(floor * 20 > price);
    let budget = (a + b - 2 * price) / 2;
    let new_a = (a - price) / 2;
    let new_b = (b - price) / 2;
    let w = -a - b - x - y;
    let old_face = -w - x - y - 2 * price;
    let after = w + (old_face - budget);
    assert_eq!(new_a + new_b, budget);
    assert_eq!(after, -2 * price - x - y - new_a - new_b);
    assert!((x + new_a) * 20 > price && (y + new_b) * 20 > price);
    assert!(price + x + new_a <= a + x && price + y + new_b <= b + y);
    kani::cover!(price == 88 && a == 118 && b == 122 && x != y && new_a == 15 && new_b == 17);
}

// The more general host check in markets.py uses twice the risk key so a
// half-atom amount remains exact. Prove its sufficient conditions member by
// member over a bounded envelope. These do not authorize a signed market.
#[kani::proof]
fn moving_cell_member() {
    let entry = i32::from(kani::any::<u8>());
    let cash = i32::from(kani::any::<u8>());
    let mark = i32::from(kani::any::<u8>());
    let funding = i32::from(kani::any::<i8>());
    let highest = i32::from(kani::any::<u8>());
    let lowest_key = i32::from(kani::any::<u8>());
    let left = i32::from(kani::any::<u8>());
    let right = i32::from(kani::any::<u8>());

    kani::assume(mark > 0 && mark < entry && entry <= highest);
    let old = entry + cash;
    kani::assume(left <= lowest_key && lowest_key <= old && old < right);
    let due = (-funding).max(0);
    kani::assume(cash >= due);
    let lower = 2 * lowest_key - (highest - mark + funding.max(0));
    kani::assume(lower >= 2 * left && lower * 10 > 21 * mark - 20 * funding);

    // A short pays negative funding, keeps half its remaining positive face
    // and checkpoints F. No use of the old average entry after rebasing.
    let gain = entry - mark + funding.max(0);
    let new_equity2 = 2 * (cash - due) + gain;
    let key2 = 2 * (mark - funding) + new_equity2;
    assert_eq!(key2, 2 * old - gain);
    assert!(key2 >= lower && key2 >= 2 * left && key2 < 2 * right);
    assert!(10 * new_equity2 > mark);
    // Equality with the lower edge requires both bounds to be tight.
    assert!(key2 > 2 * left || (highest == entry && lowest_key == old));
    kani::cover!(funding < 0 && key2 == 2 * left);
    kani::cover!(funding > 0 && gain % 2 == 1 && highest != entry);
}
