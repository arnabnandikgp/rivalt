// Six append-only hints on a disposable page. Never an authorization.
// Stale entries and overflow may force a full search. Neither can block a fill.
pub(crate) fn hint(view: &mut AccountView, margin: Address) -> Result<()> {
    let mut bytes = view.try_borrow_mut()?;
    let end = bytes.len() - 8; // Leave the existing sequence at the tail.
    let at = end - (6 * 32 + 1);
    for slot in bytes[at..end - 1].chunks_exact_mut(32) {
        if slot == margin.as_ref() {
            return Ok(());
        }
        if slot.iter().all(|x| *x == 0) {
            slot.copy_from_slice(margin.as_ref());
            return Ok(());
        }
    }
    bytes[end - 1] = 1;
    Ok(())
}
