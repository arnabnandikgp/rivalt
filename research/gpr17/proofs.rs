//! Bounded arithmetic and abstract two-page witnesses. No SBF or liveness proof.
mod rules;
use rules::*;
fn small() -> i128 {
    let x = kani::any::<u8>();
    kani::assume(x <= 15);
    x as i128
}
#[kani::proof]
fn accounting() {
    let (a, b, w) = (small(), small(), small());
    let f = a + b;
    let x = award(a, w, f);
    if f == 0 || w > f {
        assert!(x.is_none());
        kani::cover!(f == 0 && w > 0);
        return;
    }
    let x = x.unwrap();
    let y = award(b, w, f).unwrap();
    let dust = w - x - y;
    assert!(x <= a && y <= b && (0..=1).contains(&dust));
    let refund = small();
    assert_eq!(w + refund, x + y + dust + refund);
    let writeoff = f - w;
    let delta_x = (f - x - y) - writeoff;
    assert_eq!((x + y) - w + delta_x, 0);
    kani::cover!(dust == 1 && x > 0 && y > 0);
}
#[kani::proof]
fn rights() {
    let h = small();
    let debt = small();
    let own = kani::any::<bool>();
    let used = consume(h, own, debt);
    let q = small();
    let a = small();
    let b = small();
    kani::assume(q > 0 && q <= 3 && a <= b && b <= q);
    let m = h - used;
    let first = release(m, q, a).unwrap();
    let both = release(m, q, b).unwrap();
    assert!(first <= both && both <= m);
    let increment = both - first;
    assert_eq!(first + increment + m - both + used, h);
    assert_eq!(release(m, q, q), Some(m));
    assert_eq!(release(m, q, b).unwrap() - both, 0);
    if !own {
        assert_eq!(used, 0);
    }
    kani::cover!(own && used > 0 && increment > 0);
    kani::cover!(!own && debt > 0 && used == 0 && h > 0);
}
#[kani::proof]
fn membership() {
    let a = kani::any::<bool>() as u8;
    let b = kani::any::<bool>() as u8;
    let m = add(0, a).unwrap();
    assert!(!seal(m, true));
    if let Some(all) = add(m, b) {
        assert!(a != b && seal(all, true) && !seal(all, false));
        kani::cover!(a == 1 && b == 0);
    } else {
        assert_eq!(a, b);
        kani::cover!(a == b);
    }
}
#[kani::proof]
fn risk() {
    let h = small();
    let mm = small();
    let v = small() - 8;
    let peer = small() - 8;
    let contribution = v - mm + credit(h, mm, v);
    assert_eq!(
        contribution,
        if v >= mm { v - mm } else { (v + h - mm).min(0) }
    );
    if v <= mm && peer <= 0 {
        assert!(peer + contribution <= 0);
    }
    let price = small();
    let long = kani::any::<bool>();
    let key = if long { v - h } else { v + h };
    let threshold = if long { 19 * price } else { 21 * price };
    let cell = key.div_euclid(4) * 4;
    let breached = if long {
        20 * (price - key) <= price
    } else {
        20 * (key - price) <= price
    };
    let candidate = if long {
        threshold < 20 * (cell + 4)
    } else {
        threshold >= 20 * cell
    };
    assert!(!breached || candidate);
    kani::cover!(peer < 0 && v < mm && v + h + peer > mm);
    kani::cover!(breached && threshold == 20 * key);
    kani::cover!(!breached && candidate);
}
#[kani::proof]
fn progress() {
    let old = small();
    let new = small();
    let past = kani::any::<bool>() as u8;
    let m = add(0, past).unwrap();
    assert!(add(m, past).is_none());
    assert!(!seal(m, true));
    let full = add(m, 1 - past).unwrap();
    let funded = kani::any::<bool>();
    let next = if seal(full, funded) { old + new } else { old };
    let retired = seal(full, funded) && kani::any::<bool>();
    let title = if retired { next - new } else { old };
    assert_eq!(title, old);
    if !funded {
        assert!(!retired && next == old);
    }
    kani::cover!(!funded && new > 0);
    kani::cover!(retired && new > 0 && old > 0);
}
