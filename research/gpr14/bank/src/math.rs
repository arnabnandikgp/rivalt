pub const U: i128 = 1_000_000_000_000;
pub const M: i128 = U / 1000;
#[derive(Debug, Clone, Copy)]
pub struct Flow {
    pub gain: i128,
    pub gap: i128,
    pub take: i128,
}
pub fn value(t: i128, d: i128, c: i128) -> Flow {
    let transfer = d.clamp(0, c);
    let face = t - d + transfer;
    let take = transfer + (-face).clamp(0, c - transfer);
    Flow {
        gain: face.max(0),
        gap: (d - t - c).max(0),
        take,
    }
}
pub fn reduce(need: i128, ahead: i128, size: i128) -> i128 {
    (need - ahead).clamp(0, size)
}
pub fn share(face: i128, budget: i128, gross: i128) -> Option<i128> {
    if face < 0 || gross <= 0 || face > gross || budget < 0 || budget > gross {
        return None;
    }
    face.checked_mul(budget)?.checked_div(gross)
}
// A floor of cleared face never spends a carry from an uncleared source.
pub fn cleared(gain: i128, before: i128, left: i128) -> i128 {
    if before == 0 {
        gain
    } else {
        gain * (before - left) / before
    }
}

// Minimum lots that must leave a solvent source for post-cut funded maintenance.
// Entry and transfer instructions bound size to four lots.
pub fn minimum(size: i128, cash: i128, price: i128, peer: i128) -> Option<i128> {
    for k in 0..=size {
        if (size == k && peer == 0) || 20 * cash > (size - k) * price + peer {
            return Some(k);
        }
    }
    None
}
