mod math;
use math::*;

// Small signed economic inputs, exact same i128 routines as in SBF.
#[kani::proof]
fn funding_and_cash() {
    let trade = i128::from(kani::any::<i16>());
    let due = i128::from(kani::any::<i16>());
    let cash = i128::from(kani::any::<u16>());
    let f = value(trade, due, cash);
    assert_eq!(f.gain - f.gap - f.take, trade - due);
    assert!(f.gain >= 0 && f.gap >= 0 && f.take >= 0 && f.take <= cash);
    assert!(f.gap == 0 || (f.take == cash && f.gain == 0));
    kani::cover!(due > cash && cash > 0 && f.gain > 0);
    kani::cover!(f.gap > 0 && f.take > 0);
}

#[kani::proof]
fn contiguous_capacity() {
    let need = i128::from(kani::any::<u32>());
    let prefix = i128::from(kani::any::<u32>());
    let here = i128::from(kani::any::<u8>());
    let next = i128::from(kani::any::<u8>());
    let a = reduce(need, prefix, here);
    let b = reduce(need, prefix + here, next);
    assert!(a >= 0 && b >= 0 && a <= here && b <= next);
    assert!(b == 0 || a == here);
    assert_eq!(a + b, reduce(need, prefix, here + next));
    kani::cover!(a > 0 && b > 0 && b < next);
}

#[kani::proof]
fn owner_carry() {
    let a = i128::from(kani::any::<u8>() & 7);
    let b = i128::from(kani::any::<u8>() & 7);
    let g = i128::from(kani::any::<u8>() & 15);
    let paid = i128::from(kani::any::<u8>() & 15);
    kani::assume(g > 0 && paid <= g && a + b <= g);
    let both = share(a + b, paid, g).unwrap();
    let single = share(a, paid, g).unwrap() + share(b, paid, g).unwrap();
    assert!(single <= both && both <= single + 1 && both <= paid);
    kani::cover!(a != b && both > single);
}

#[kani::proof]
fn partial_unlock() {
    let q = i128::from(kani::any::<u8>() & 7);
    let left = i128::from(kani::any::<u8>() & 7);
    let face = i128::from(kani::any::<u8>());
    kani::assume(left <= q && q <= 4);
    let available = cleared(face, q, left);
    assert!(available >= 0 && available <= face);
    assert!(left != 0 || available == face);
    assert!(left == 0 || face == 0 || available < face);
    kani::cover!(q == 4 && available > 0 && available < face);
}
