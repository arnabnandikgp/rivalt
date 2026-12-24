// Bounds apply to the optional exact tail of the G2 instruction only.
pub(crate) const LIMIT: usize = 6;

pub(crate) fn covers(members: u32, lower: u32, outside: u32) -> bool {
    lower.checked_add(outside) == Some(members)
}

pub(crate) fn exact_pair(pool: i128, lots: i128) -> bool {
    pool >= 0 && lots > 0 && pool % lots <= (lots - 1) / 2
}

pub(crate) fn bump_cash(whole: i128, extra: i128, n: i128) -> Option<i128> {
    if !(0..=3 * LIMIT as i128).contains(&extra) || !(1..=100_000).contains(&n) {
        return None;
    }
    let observed = whole.checked_add(extra)?;
    (observed <= 26 * n && observed >= 22 * n).then_some(observed)
}
