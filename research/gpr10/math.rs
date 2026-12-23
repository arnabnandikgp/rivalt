// One independently owned gain per short in the signed class. Round ONCE
// after combining every unit of a given owner's face. No atom rounding.
fn apportion(pool: i128, singles: i128, large: i128) -> Option<(i128, i128, i128, i128)> {
    if singles <= 0 || large <= 1 || pool <= 0 {
        return None;
    }
    let den = singles.checked_add(large)?;
    let single = pool / den;
    let spread = pool.checked_mul(large)? / den;
    let dust = pool
        .checked_sub(single.checked_mul(singles)?)?
        .checked_sub(spread)?;
    let locked = spread.checked_sub(1)?.checked_div(large)?.checked_add(1)?;
    (single > 0 && dust >= 0 && dust <= singles && locked > 0 && locked <= spread)
        .then_some((single, spread, locked, dust))
}
fn oldest_first(need: i128, old: i128, recent: i128) -> Option<(i128, i128)> {
    if need <= 0 || old < 0 || recent < 0 {
        return None;
    }
    let first = need.min(old);
    let next = need - first;
    (next <= recent).then_some((first, next))
}
