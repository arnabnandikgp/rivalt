#[derive(Default)]
struct Exceptions {
    // Per side and per shard, excluding the always-explicit newer short.
    outside: [[u32; 2]; 2],
    extra: [i128; 2],
    paired: bool,
}

// Margin, IP, record. Each alternate short also supplies the canonical
// sibling IP (possibly absent), and its record if present.
#[inline(never)]
fn exceptions(a: &mut Accounts, c: &OffsetWave, size: u32) -> Result<Exceptions> {
    require!(size as usize <= LIMIT, Fault::Capacity);
    let mut t = Exceptions::default();
    let mut owners = [Address::default(); LIMIT];
    let mut j = 20usize; // four pages, two pivots, wallet, counters, survivor page
    for i in 0..size as usize {
        require!(j + 3 <= a.views.len(), Fault::IncompletePortfolio);
        let who = owner(a, j, c.layout.domain, 0)?;
        let margin = *a.views[j].address();
        let ip: Isolated = a.read(j + 1)?;
        let r: ExecutionRecord = a.read(j + 2)?;
        require!(
            ip.margin == margin
                && ip.sub_id == 0
                && r.financial == *a.views[j + 1].address()
                && key(&[b"exec", r.financial.as_ref()]) == *a.views[j + 2].address()
                && r.cohort_generation == 1,
            Fault::IncompletePortfolio
        );
        for ix in j..j + 3 {
            a.witness(*a.views[ix].address(), Fault::IncompletePortfolio)?;
        }
        j += 3;
        // early() verifies the old basis, location, side, funding, cash,
        // subaccount address, order state and original generation.
        let q = early(&ip, &r, &c.layout)?;
        let canonical = key(&[b"margin", who.as_ref(), &33u32.to_le_bytes()]);
        let sh = r.shard as usize;
        if q == 1 {
            // A cold one-lot long can be counted only with exactly 55.
            require!(
                margin == canonical && (56..=58).contains(&ip.cash),
                Fault::IncompletePortfolio
            );
            t.outside[0][sh] += 1;
            t.extra[sh] += i128::from(ip.cash - 55);
        } else {
            // Root identity proves exclusion, even with identical payoffs.
            require!(
                q == -1
                    && margin != canonical
                    && who != c.evidence.late_owner
                    && !owners[..i].contains(&who),
                Fault::IncompletePortfolio
            );
            owners[i] = who;
            t.outside[1][sh] += 1;
            let sibling = key(&[
                b"iso",
                canonical.as_ref(),
                &c.layout.market.to_le_bytes(),
                &0u16.to_le_bytes(),
            ]);
            require!(
                a.witness(sibling, Fault::IncompletePortfolio)? == j,
                Fault::IncompletePortfolio
            );
            if a.views[j].data_len() != 0 {
                let other: Isolated = a.read(j)?;
                let rid = key(&[b"exec", sibling.as_ref()]);
                require!(
                    a.witness(rid, Fault::IncompletePortfolio)? == j + 1,
                    Fault::IncompletePortfolio
                );
                let record: ExecutionRecord = a.read(j + 1)?;
                require!(
                    other.margin == canonical
                        && other.sub_id == 0
                        && record.financial == sibling
                        && early(&other, &record, &c.layout)? == -1,
                    Fault::IncompletePortfolio
                );
                t.paired = true;
                j += 1;
            }
            j += 1;
        }
    }
    require!(j == a.views.len(), Fault::IncompletePortfolio);
    Ok(t)
}

// Compare per shard. The newer short is authenticated and moved by pivot
// later in the same atomic transition. It was never a certified quantity.
#[inline(never)]
fn cover(a: &mut Accounts, c: &OffsetWave, t: &Exceptions) -> Result<()> {
    let n = c.evidence.group_members;
    let mut uncounted_short = 0;
    for (side, (loc, expected)) in [(OLD_LONG, n), (OLD_SHORT, n / 3 + 1)]
        .into_iter()
        .enumerate()
    {
        let mut total = 0u32;
        for sh in 0..2 {
            let j = a.page(c.layout.market, sh, loc)?;
            let view = &a.views[j];
            let (_, cell) = ticks::read_cell(view, &c.layout, sh, loc)?;
            require!(
                cell.generation == 2 && cell.members > 0,
                Fault::StaleMembership
            );
            let lower = ticks::certified(view, loc)?;
            let outside = t.outside[side][sh as usize];
            if !covers(cell.members, lower, outside) {
                require!(
                    side == 1 && covers(cell.members, lower, outside + 1),
                    Fault::IncompletePortfolio
                );
                uncounted_short += 1;
            }
            total = total.checked_add(cell.members).ok_or(Fault::Arithmetic)?;
        }
        require!(total == expected, Fault::IncompletePortfolio);
    }
    require!(uncounted_short == 1, Fault::IncompletePortfolio);
    Ok(())
}
