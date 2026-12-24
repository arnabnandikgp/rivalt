//! Pure arithmetic in current units. The cap operates in units times BPS.
pub fn credit(h: i128, m: i128, v: i128) -> i128 {
    h.min((m - v).max(0))
}
pub fn award(face: i128, budget: i128, total: i128) -> Option<i128> {
    if total <= 0 || face < 0 || budget < 0 || budget > total || face > total {
        return None;
    }
    face.checked_mul(budget).map(|p| p / total)
}
pub fn release(h: i128, q: i128, closed: i128) -> Option<i128> {
    if q <= 0 || h < 0 || closed < 0 || closed > q {
        return None;
    }
    h.checked_mul(closed).map(|p| p / q)
}
pub fn consume(h: i128, own: bool, debt: i128) -> i128 {
    if own {
        h.min(debt.max(0))
    } else {
        0
    }
}
pub fn add(mask: u8, slot: u8) -> Option<u8> {
    if slot >= 2 || mask & (1 << slot) != 0 {
        return None;
    }
    Some(mask | (1 << slot))
}
pub fn seal(mask: u8, fee_paid: bool) -> bool {
    mask == 3 && fee_paid
}
