use super::*;
use ticks::MemberChange;

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct TickMember {
    pub side: u8,
    pub page_id: i64,
    pub offset: u8,
    pub incarnation: u64,
    pub generation: u64,
    pub q: i128,
    pub w: i128,
    pub cash: u128,
}

impl TickMember {
    pub(super) fn at(location: Location, generation: u64, c: Contribution) -> Result<Self> {
        Ok(Self {
            side: location.side,
            page_id: location.page,
            offset: location.offset,
            incarnation: 1,
            generation,
            q: c.q,
            w: c.w,
            cash: u128::try_from(c.cash).map_err(|_| Fault::Arithmetic)?,
        })
    }
}

#[event]
pub struct TickMembershipChanged {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub shard: u16,
    pub position: Address,
    pub sequence: u64,
    pub before: Option<TickMember>,
    pub after: Option<TickMember>,
}

pub(super) struct Movement {
    position: Address,
    sequence: u64,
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
        Self::plan_funded(a, layout, r, ip, post, post_cash, ip.fraction())
    }
    pub(super) fn plan_funded(
        a: &mut Accounts,
        layout: &RiskLayout,
        r: &ExecutionRecord,
        ip: &Isolated,
        post: Position,
        post_cash: u64,
        post_fraction: u64,
    ) -> Result<Self> {
        Self::for_order_state(
            a,
            layout,
            r,
            ip,
            post,
            post_cash,
            post_fraction,
            ip.core.has_orders(),
        )
    }
    pub(super) fn for_order_state(
        a: &mut Accounts,
        layout: &RiskLayout,
        r: &ExecutionRecord,
        ip: &Isolated,
        post: Position,
        post_cash: u64,
        post_fraction: u64,
        post_has_orders: bool,
    ) -> Result<Self> {
        require!(
            (r.indexed == 2) == ip.core.has_orders(),
            Fault::StaleMembership
        );
        require!(
            !cfg!(feature = "local-collective-receipts")
                || ip.core.reservations == 0
                || ip.core.has_orders(),
            Fault::Obligation
        );
        let before = contribution(ip.core.financial()?, ip.cash, ip.fraction())?;
        let after = contribution(post, post_cash, post_fraction)?;
        let old = match r.checked_old(before, layout)? {
            Some(l) => Some((
                a.page(layout.market, r.shard, l)?,
                l,
                before,
                r.cohort_generation,
            )),
            None => None,
        };
        let new = match if post_has_orders {
            None
        } else {
            Location::at(after, layout.tick_width)?
        } {
            Some(l) => Some((a.page(layout.market, r.shard, l)?, l, after)),
            None => None,
        };
        Ok(Self {
            position: r.financial,
            sequence: r.sequence.checked_add(1).ok_or(Fault::Arithmetic)?,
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
    for (participant, change) in moves {
        let before = change
            .old
            .map(|(_, l, c, g)| TickMember::at(l, g, c))
            .transpose()?;
        let after = match (change.new, locations[*participant]) {
            (Some((_, l, c)), Some((actual, g))) if actual == l => Some(TickMember::at(l, g, c)?),
            (None, None) => None,
            _ => return Err(Fault::StaleMembership.into()),
        };
        emit!(TickMembershipChanged {
            schema: VERSION,
            domain: layout.domain,
            market: layout.market,
            shard: change.shard,
            position: change.position,
            sequence: change.sequence,
            before,
            after,
        });
    }
    Ok(locations)
}
