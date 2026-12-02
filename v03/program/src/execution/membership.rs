use super::*;
use rivalt_v03_core::cohort::MemberChange;

pub(super) struct Movement {
    shard: u16,
    old: Option<(usize, Location, Contribution, u64)>,
    new: Option<(usize, Location, Contribution)>,
}
impl Movement {
    pub(super) fn plan(
        a: &mut Accounts,
        layout: &RiskLayout,
        r: &ExecutionRecord,
        ip: &Isolated,
        post: Position,
        post_cash: u64,
    ) -> Result<Self> {
        let before = contribution(ip.core.financial()?, ip.cash)?;
        let after = contribution(post, post_cash)?;
        let old = match r.checked_old(before, layout)? {
            Some(l) => Some((
                a.page(layout.market, r.shard, l)?,
                l,
                before,
                r.cohort_generation,
            )),
            None => None,
        };
        let new = match Location::at(after, layout.tick_width)? {
            Some(l) => Some((a.page(layout.market, r.shard, l)?, l, after)),
            None => None,
        };
        Ok(Self {
            shard: r.shard,
            old,
            new,
        })
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
struct Cell {
    view: usize,
    location: Location,
    shard: u16,
}

/// A three-participant fill can change at most six cells. A same-cell resize
/// is a single edit, including when several winners share the physical page.
#[inline(never)]
pub(super) fn apply_movements(
    a: &mut Accounts,
    layout: &RiskLayout,
    moves: &[(usize, Movement)],
) -> Result<[Option<(Location, u64)>; 4]> {
    require!(
        moves.len() <= 3 && moves.iter().all(|(i, _)| *i < 4),
        Fault::Capacity
    );
    let mut cells = Vec::with_capacity(moves.len() * 2);
    for (_, m) in moves {
        let old = m.old.map(|(view, location, _, _)| Cell {
            view,
            location,
            shard: m.shard,
        });
        let new = m.new.map(|(view, location, _)| Cell {
            view,
            location,
            shard: m.shard,
        });
        for cell in [old, new].into_iter().flatten() {
            if !cells.contains(&cell) {
                cells.push(cell);
            }
        }
    }
    let mut locations = [None; 4];
    let mut changes = Vec::with_capacity(moves.len());
    for cell in cells {
        changes.clear();
        let mut arrivals = [None; 3];
        for (n, (participant, m)) in moves.iter().enumerate() {
            let before = m
                .old
                .filter(|(i, l, _, _)| *i == cell.view && *l == cell.location)
                .map(|(_, _, c, g)| (c, g));
            let after = m
                .new
                .filter(|(i, l, _)| *i == cell.view && *l == cell.location)
                .map(|(_, _, c)| c);
            if after.is_some() {
                arrivals[n] = Some(*participant);
            }
            if before.is_some() || after.is_some() {
                changes.push(MemberChange { before, after });
            }
        }
        let generation = ticks::apply_cell(
            &mut a.views[cell.view],
            layout,
            cell.shard,
            cell.location,
            &changes,
        )?;
        for i in arrivals.into_iter().flatten() {
            locations[i] = Some((cell.location, generation));
        }
    }
    Ok(locations)
}
