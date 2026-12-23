// Persistent lower bound. Removing an uncertified row can undercount, never overcount.
pub(crate) fn could_cover(q: i128) -> bool {
    matches!(q, -1 | 1 | 2)
}
pub(crate) fn remove_possible(bound: u32, q: i128) -> u32 {
    bound.saturating_sub(u32::from(could_cover(q)))
}
pub(crate) fn include_verified(bound: u32, members: u32) -> Option<u32> {
    bound.checked_add(1).filter(|n| *n <= members)
}
