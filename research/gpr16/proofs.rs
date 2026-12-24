//! Finite arithmetic obligations only. Production account handling is outside this model.
#[kani::proof]
fn two_holders() {
    let a = kani::any::<u8>() as u16;
    let b = kani::any::<u8>() as u16;
    let loss = kani::any::<u8>() as u16;
    kani::assume(a <= 15 && b <= 15 && loss > 0 && loss <= a + b);
    let gross = a + b;
    let budget = gross - loss;
    let x = (a * budget) / gross;
    let y = (b * budget) / gross;
    assert!(x <= a && y <= b);
    assert!(x + y <= budget && budget - x - y <= 1);
    assert_eq!((a - x) + (b - y), loss + budget - x - y);
    kani::cover!(x + y < budget && x > 0 && y > 0);
}

#[kani::proof]
fn rebased_short() {
    let k = kani::any::<u8>() as i32;
    let cash = kani::any::<u8>() as i32;
    let mark = kani::any::<u8>() as i32;
    let funding = kani::any::<i8>() as i32;
    let key = k + cash;
    let threshold = 21 * mark - 20 * funding;
    let equity = cash + k - mark + funding;
    let breached = 20 * equity <= mark;
    // Cell [lower, lower + 4) includes the exact short coordinate.
    let lower = (key / 4) * 4;
    if breached {
        assert!(threshold >= 20 * lower);
    }
    if threshold >= 20 * (lower + 4) {
        assert!(breached);
    }
    kani::cover!(breached && threshold < 20 * (lower + 4));
}

#[kani::proof]
fn rebased_long() {
    let key = kani::any::<i16>() as i32;
    let mark = kani::any::<u8>() as i32;
    let funding = kani::any::<i8>() as i32;
    let threshold = 19 * mark - 20 * funding;
    let breached = 20 * (mark - funding - key) <= mark;
    let lower = key.div_euclid(4) * 4;
    if breached {
        assert!(threshold < 20 * (lower + 4));
    }
    if threshold <= 20 * lower {
        assert!(breached);
    }
    kani::cover!(breached && threshold > 20 * lower && key < 0);
}

#[kani::proof]
fn reserve_partition() {
    let old = kani::any::<u8>() as u16;
    let open = kani::any::<bool>();
    let paid = if open { 0 } else { old };
    let residual = old - paid;
    let pool = kani::any::<u8>() as u16;
    let collection = kani::any::<u8>() as u16;
    let budget = pool + collection;
    assert_eq!(old + pool + collection, paid + residual + budget);
    if open {
        assert_eq!(residual, old);
    }
    kani::cover!(old > 0 && paid == 0 && budget > old);
}
