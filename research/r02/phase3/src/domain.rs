//! Enumerate singles and pair intervals on a small exact oracle workload.
//! Caller must bound the amount of work separately before using exhaustive enumeration.
pub type Domain = Option<(u64, u64)>;

pub fn pair(total: u64, a: Domain, b: Domain) -> Domain {
    let (al, ah) = a?;
    let (bl, bh) = b?;
    let lo = al.max(total.saturating_sub(bh));
    let hi = ah.min(total.checked_sub(bl)?);
    (lo <= hi).then_some((lo, hi))
}
pub fn allocations<const N: usize>(
    total: u64,
    domains: [Domain; N],
    mut visit: impl FnMut([u64; N]),
) {
    for i in 0..N {
        if domains[i].is_some_and(|(l, h)| (l..=h).contains(&total)) {
            let mut lots = [0; N];
            lots[i] = total;
            visit(lots);
        }
        for j in i + 1..N {
            if let Some((lo, hi)) = pair(total, domains[i], domains[j]) {
                for q in lo..=hi {
                    let mut lots = [0; N];
                    lots[i] = q;
                    lots[j] = total - q;
                    visit(lots);
                }
            }
        }
    }
}
