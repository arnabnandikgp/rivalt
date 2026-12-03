//! Immutable risk layout, allocated-page directory and mutable per-position membership.
use super::*;
const EXACT_CASH: bool = cfg!(feature = "local-exact-lane-cash");
pub(crate) type Contribution = rivalt_v03_core::risk::RiskContribution<EXACT_CASH>;
pub(crate) type MemberChange = rivalt_v03_core::cohort::RiskMemberChange<EXACT_CASH>;
type StoredCohort = rivalt_v03_core::cohort::RiskCohort<EXACT_CASH>;
use solana_sha256_hasher::hashv;

pub const TICKS: usize = 64;
pub const CELL_BYTES: usize = 60;
// Schema 4 keeps the 60-byte economic cells contiguous and appends each cell's active whole atoms.
pub const PAGE_DATA_BYTES: usize = TICKS * CELL_BYTES
    + if cfg!(feature = "local-cohort-pages") {
        8 * TICKS
    } else {
        0
    };
pub const ROOT_LEVEL: u8 = 10;
const MAX_RISK_SHARDS: u16 = 32;

#[account(borsh)]
#[derive(InitSpace)]
pub struct RiskLayout {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: u32,
    pub tick_width: u64,
    pub shards: u16,
    pub cohort_base_cap: u64,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct RiskDirectory {
    pub version: u8,
    pub bump: u8,
    pub market: u32,
    pub side: u8,
    pub shard: u16,
    pub level: u8,
    pub prefix: u64,
    pub allocated: u64,
}
/// The 64 fixed-size cohort records follow this Borsh header; ordinary moves edit only their own cells.
#[account(borsh)]
#[derive(InitSpace)]
pub struct RiskTickPage {
    pub version: u8,
    pub bump: u8,
    pub market: u32,
    pub side: u8,
    pub shard: u16,
    pub page_id: i64,
    pub incarnation: u64,
    pub occupied: u64,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct ExecutionRecord {
    pub version: u8,
    pub bump: u8,
    pub financial: Address,
    pub domain: Address,
    pub cross: u8,
    pub market: u32,
    pub shard: u16,
    pub indexed: u8,
    pub side: u8,
    pub page_id: i64,
    pub offset: u8,
    pub incarnation: u64,
    pub cohort_generation: u64,
    pub sequence: u64,
    pub order_nonce: u64,
}
#[derive(Accounts)]
pub struct ConfigureRiskLayout {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=governance,space=8+RiskLayout::INIT_SPACE,seeds=[b"risk_layout",&market.id.to_le_bytes()],bump)]
    pub layout: BorshAccount<RiskLayout>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
#[instruction(side:u8,shard:u16)]
pub struct PrepareDirectoryRoot {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"risk_layout",&layout.market.to_le_bytes()],bump=layout.bump,constraint=layout.version==VERSION @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(init,payer=payer,space=8+RiskDirectory::INIT_SPACE,seeds=[b"rdir",&layout.market.to_le_bytes(),&[side],&shard.to_le_bytes(),&[ROOT_LEVEL],&0u64.to_le_bytes()],bump)]
    pub node: BorshAccount<RiskDirectory>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
#[instruction(level:u8,prefix:u64)]
pub struct PrepareDirectoryChild {
    #[account(mut)]
    pub payer: Signer,
    #[account(mut,seeds=[b"rdir",&parent.market.to_le_bytes(),&[parent.side],&parent.shard.to_le_bytes(),&[parent.level],&parent.prefix.to_le_bytes()],bump=parent.bump,constraint=parent.version==VERSION @ Fault::RiskLayout)]
    pub parent: BorshAccount<RiskDirectory>,
    #[account(init,payer=payer,space=8+RiskDirectory::INIT_SPACE,seeds=[b"rdir",&parent.market.to_le_bytes(),&[parent.side],&parent.shard.to_le_bytes(),&[level],&prefix.to_le_bytes()],bump)]
    pub node: BorshAccount<RiskDirectory>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
#[instruction(page_id:i64)]
pub struct PrepareTickPage {
    #[account(mut)]
    pub payer: Signer,
    #[account(mut,seeds=[b"rdir",&leaf.market.to_le_bytes(),&[leaf.side],&leaf.shard.to_le_bytes(),&[0],&leaf.prefix.to_le_bytes()],bump=leaf.bump,constraint=leaf.version==VERSION && leaf.level==0 @ Fault::RiskLayout)]
    pub leaf: BorshAccount<RiskDirectory>,
    #[account(init,payer=payer,space=8+RiskTickPage::INIT_SPACE+PAGE_DATA_BYTES,seeds=[b"tick",&leaf.market.to_le_bytes(),&[leaf.side],&leaf.shard.to_le_bytes(),&page_id.to_le_bytes()],bump)]
    pub page: BorshAccount<RiskTickPage>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct PreparePositionRecord {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"risk_layout",&layout.market.to_le_bytes()],bump=layout.bump,constraint=layout.version==VERSION @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.domain==layout.domain @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&layout.market.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,constraint=position.version==VERSION && position.closed==0 && position.core.market==layout.market && position.core.q==0 @ Fault::StaleMembership)]
    pub position: BorshAccount<Isolated>,
    #[account(init,payer=payer,space=8+ExecutionRecord::INIT_SPACE,seeds=[b"exec",position.address().as_ref()],bump)]
    pub record: BorshAccount<ExecutionRecord>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct PrepareCrossRecord {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,constraint=margin.version==VERSION && margin.mode==1 && margin.kind==0 && margin.closed==0 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=payer,space=8+ExecutionRecord::INIT_SPACE,seeds=[b"exec",margin.address().as_ref()],bump)]
    pub record: BorshAccount<ExecutionRecord>,
    pub system_program: Program<System>,
}

pub(super) fn configure(
    ctx: &mut Context<ConfigureRiskLayout>,
    tick_width: u64,
    shards: u16,
    cap: u64,
) -> Result<()> {
    require!(
        tick_width > 0
            && i128::from(tick_width) <= rivalt_v03_core::MAX_ORACLE_PRICE
            && shards.is_power_of_two()
            && shards <= MAX_RISK_SHARDS
            && cap > 0,
        Fault::RiskLayout
    );
    let l = &mut ctx.accounts.layout;
    l.version = VERSION;
    l.bump = ctx.bumps.layout;
    l.domain = ctx.accounts.market.domain;
    l.market = ctx.accounts.market.id;
    l.tick_width = tick_width;
    l.shards = shards;
    l.cohort_base_cap = cap;
    Ok(())
}
fn init_dir(
    n: &mut RiskDirectory,
    bump: u8,
    market: u32,
    side: u8,
    shard: u16,
    level: u8,
    prefix: u64,
) {
    n.version = VERSION;
    n.bump = bump;
    n.market = market;
    n.side = side;
    n.shard = shard;
    n.level = level;
    n.prefix = prefix;
}
pub(super) fn root(ctx: &mut Context<PrepareDirectoryRoot>, side: u8, shard: u16) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(side <= 1 && shard < a.layout.shards, Fault::RiskLayout);
    init_dir(
        &mut a.node,
        ctx.bumps.node,
        a.layout.market,
        side,
        shard,
        ROOT_LEVEL,
        0,
    );
    Ok(())
}
pub(super) fn child(
    ctx: &mut Context<PrepareDirectoryChild>,
    level: u8,
    prefix: u64,
) -> Result<()> {
    let a = &mut ctx.accounts;
    let p = &mut a.parent;
    require!(
        level < ROOT_LEVEL
            && level + 1 == p.level
            && prefix >> 6 == p.prefix
            && (p.level != ROOT_LEVEL || prefix < 16),
        Fault::RiskLayout
    );
    p.allocated |= 1_u64 << (prefix & 63);
    init_dir(
        &mut a.node,
        ctx.bumps.node,
        p.market,
        p.side,
        p.shard,
        level,
        prefix,
    );
    Ok(())
}
#[event]
pub struct RiskPagePrepared {
    pub schema: u8,
    pub market: u32,
    pub side: u8,
    pub shard: u16,
    pub page_id: i64,
    pub incarnation: u64,
    pub page: Address,
}

pub(super) fn page(ctx: &mut Context<PrepareTickPage>, page_id: i64) -> Result<()> {
    let a = &mut ctx.accounts;
    let n = &mut a.leaf;
    let biased = (page_id as u64) ^ (1_u64 << 63);
    require!(n.prefix == biased >> 6, Fault::RiskLayout);
    n.allocated |= 1_u64 << (biased & 63);
    let p = &mut a.page;
    p.version = VERSION;
    p.bump = ctx.bumps.page;
    p.market = n.market;
    p.side = n.side;
    p.shard = n.shard;
    p.page_id = page_id;
    p.incarnation = 1;
    emit!(RiskPagePrepared {
        schema: VERSION,
        market: p.market,
        side: p.side,
        shard: p.shard,
        page_id: p.page_id,
        incarnation: p.incarnation,
        page: *p.address(),
    });
    Ok(())
}
pub fn position_shard(key: Address, market: u32, shards: u16) -> Result<u16> {
    require!(
        shards.is_power_of_two() && shards <= MAX_RISK_SHARDS,
        Fault::RiskLayout
    );
    let h = hashv(&[key.as_ref(), &market.to_le_bytes(), &[VERSION]]).to_bytes();
    Ok(u16::from_le_bytes([h[0], h[1]]) & (shards - 1))
}
pub(super) fn prepare_position(ctx: &mut Context<PreparePositionRecord>) -> Result<()> {
    let a = &mut ctx.accounts;
    let r = &mut a.record;
    r.version = VERSION;
    r.bump = ctx.bumps.record;
    r.financial = *a.position.address();
    r.domain = a.layout.domain;
    r.market = a.layout.market;
    r.shard = position_shard(r.financial, r.market, a.layout.shards)?;
    r.sequence = 1;
    Ok(())
}
pub(super) fn prepare_cross(ctx: &mut Context<PrepareCrossRecord>) -> Result<()> {
    let a = &mut ctx.accounts;
    let r = &mut a.record;
    require!(
        a.margin.slots.iter().all(|leg| leg.q == 0),
        Fault::StaleMembership
    );
    r.version = VERSION;
    r.bump = ctx.bumps.record;
    r.financial = *a.margin.address();
    r.domain = a.margin.domain;
    r.cross = 1;
    r.sequence = 1;
    Ok(())
}

#[derive(
    AnchorSerialize,
    AnchorDeserialize,
    InitSpace,
    IdlType,
    Default,
    Clone,
    Copy,
    PartialEq,
    Eq,
    Debug,
)]
pub struct Cohort {
    pub members: u32,
    pub generation: u64,
    pub q: i128,
    pub w: i128,
    pub cash: u128,
}
const _: () = assert!(Cohort::INIT_SPACE == CELL_BYTES);

impl Cohort {
    fn state(self) -> StoredCohort {
        StoredCohort {
            members: self.members,
            generation: self.generation,
            q: self.q,
            w: self.w,
            cash: self.cash,
        }
    }
    fn from_state(state: StoredCohort) -> Self {
        Self {
            members: state.members,
            generation: state.generation,
            q: state.q,
            w: state.w,
            cash: state.cash,
        }
    }
    fn error(err: rivalt_v03_core::cohort::Error) -> Fault {
        use rivalt_v03_core::cohort::Error;
        match err {
            Error::Membership => Fault::StaleMembership,
            Error::MemberCount => Fault::Capacity,
            Error::BaseCapacity => Fault::CohortFull,
            Error::Arithmetic => Fault::Arithmetic,
        }
    }
    #[cfg(test)]
    fn update(self, value: Contribution, add: bool, cap: u64, generation: u64) -> Result<Self> {
        let change = MemberChange {
            before: (!add).then_some((value, generation)),
            after: add.then_some(value),
        };
        Ok(Self::from_state(
            self.state().apply(&[change], cap).map_err(Self::error)?,
        ))
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) struct Location {
    pub side: u8,
    pub page: i64,
    pub offset: u8,
}
impl Location {
    pub fn at(c: Contribution, width: u64) -> Result<Option<Self>> {
        if c.q == 0 {
            return Ok(None);
        }
        let (_, page, offset) = c
            .tick(i128::from(width) * rivalt_v03_core::PRICE_QUANTUM)
            .map_err(|_| Fault::RiskLayout)?;
        Ok(Some(Self {
            side: u8::from(c.q < 0),
            page: i64::try_from(page).map_err(|_| Fault::RiskLayout)?,
            offset,
        }))
    }
    pub fn address(self, market: u32, shard: u16) -> (Address, u8) {
        find_program_address(
            &[
                b"tick",
                &market.to_le_bytes(),
                &[self.side],
                &shard.to_le_bytes(),
                &self.page.to_le_bytes(),
            ],
            &ID,
        )
    }
}
impl ExecutionRecord {
    pub(crate) fn checked_old(
        &self,
        c: Contribution,
        layout: &RiskLayout,
    ) -> Result<Option<Location>> {
        require!(
            self.cross == 0
                && self.market == layout.market
                && self.domain == layout.domain
                && self.shard < layout.shards,
            Fault::StaleMembership
        );
        if cfg!(feature = "local-durable-intents") && self.indexed == 2 {
            require!(
                self.incarnation == 0 && self.cohort_generation == 0,
                Fault::StaleMembership
            );
            return Ok(None);
        }
        let old = Location::at(c, layout.tick_width)?;
        match old {
            None => {
                require!(self.indexed == 0, Fault::StaleMembership);
            }
            Some(loc) => {
                require!(
                    self.indexed == 1
                        && self.incarnation == 1
                        && self.cohort_generation > 0
                        && self.side == loc.side
                        && self.page_id == loc.page
                        && self.offset == loc.offset,
                    Fault::StaleMembership
                );
            }
        }
        Ok(old)
    }
    pub(crate) fn set_location(&mut self, location: Option<(Location, u64)>) {
        if let Some((loc, gen)) = location {
            self.indexed = 1;
            self.side = loc.side;
            self.page_id = loc.page;
            self.offset = loc.offset;
            self.incarnation = 1;
            self.cohort_generation = gen;
        } else {
            if self.indexed != 2 {
                self.indexed = 0;
            }
            self.side = 0;
            self.page_id = 0;
            self.offset = 0;
            self.incarnation = 0;
            self.cohort_generation = 0;
        }
    }
}

fn read_cell(
    view: &AccountView,
    layout: &RiskLayout,
    shard: u16,
    location: Location,
) -> Result<(RiskTickPage, Cohort)> {
    use anchor_lang::{AccountDeserialize, BORSH_CONFIG};
    let (key, bump) = location.address(layout.market, shard);
    require!(
        view.address() == &key && view.owner() == &ID && !view.executable(),
        Fault::MissingPreparedPage
    );
    let bytes = view.try_borrow()?;
    let header_len = 8 + RiskTickPage::INIT_SPACE;
    require!(
        bytes.len() == header_len + PAGE_DATA_BYTES,
        Fault::RiskLayout
    );
    let page =
        RiskTickPage::try_deserialize(&mut &bytes[..header_len]).map_err(|_| Fault::RiskLayout)?;
    require!(
        page.version == VERSION
            && page.market == layout.market
            && page.shard == shard
            && page.bump == bump
            && page.side == location.side
            && page.page_id == location.page
            && page.incarnation == 1
            && usize::from(location.offset) < TICKS,
        Fault::RiskLayout
    );
    let start = header_len + usize::from(location.offset) * CELL_BYTES;
    let cell: Cohort =
        anchor_lang::wincode::config::deserialize(&bytes[start..start + CELL_BYTES], BORSH_CONFIG)
            .map_err(|_| Fault::RiskLayout)?;
    require!(
        (page.occupied & (1u64 << location.offset) != 0) == (cell.members > 0),
        Fault::RiskLayout
    );
    Ok((page, cell))
}

/// Authenticate the complete historical source without enumerating individual members.
pub(crate) fn frozen_cell(
    view: &AccountView,
    layout: &RiskLayout,
    shard: u16,
    location: Location,
    generation: u64,
) -> Result<(Cohort, rivalt_v03_core::receipt::CohortCash)> {
    require!(
        cfg!(feature = "local-cohort-pages") && shard < layout.shards,
        Fault::RiskLayout
    );
    let (_, cell) = read_cell(view, layout, shard, location)?;
    require!(
        cell.members > 0 && cell.generation == generation,
        Fault::StaleMembership
    );
    let data = view.try_borrow()?;
    let at = 8 + RiskTickPage::INIT_SPACE + TICKS * CELL_BYTES + 8 * usize::from(location.offset);
    let whole_atoms =
        u64::from_le_bytes(data[at..at + 8].try_into().map_err(|_| Fault::RiskLayout)?);
    Ok((
        cell,
        rivalt_v03_core::receipt::CohortCash {
            units: i128::try_from(cell.cash).map_err(|_| Fault::Arithmetic)?,
            whole_atoms,
        },
    ))
}

/// Retire this generation only as part of a funded aggregate transfer. The surrounding
/// transaction also posts both reserves and the backstop's new risk membership.
pub(crate) fn retire_cell(
    view: &mut AccountView,
    layout: &RiskLayout,
    shard: u16,
    location: Location,
    old: Cohort,
) -> Result<u64> {
    use anchor_lang::BorshConfig;
    require!(
        cfg!(feature = "local-cohort-pages") && view.is_writable(),
        Fault::MissingPreparedPage
    );
    let (mut page, actual) = read_cell(view, layout, shard, location)?;
    require!(actual == old && old.members > 0, Fault::StaleMembership);
    let generation = old.generation.checked_add(1).ok_or(Fault::Arithmetic)?;
    let empty = Cohort {
        generation,
        ..Cohort::default()
    };
    page.occupied &= !(1u64 << location.offset);
    let mut data = view.try_borrow_mut()?;
    let (header, cells) = data.split_at_mut(8 + RiskTickPage::INIT_SPACE);
    let at = usize::from(location.offset) * CELL_BYTES;
    <Cohort as SchemaWrite<BorshConfig>>::write(&mut cells[at..at + CELL_BYTES], &empty)
        .map_err(|_| Fault::RiskLayout)?;
    let at = TICKS * CELL_BYTES + 8 * usize::from(location.offset);
    cells[at..at + 8].fill(0);
    <RiskTickPage as SchemaWrite<BorshConfig>>::write(&mut header[8..], &page)
        .map_err(|_| Fault::RiskLayout)?;
    Ok(generation)
}

/// Check a nominee's saved generation before its inventory is used to rank any allocation.
pub(crate) fn verify_member(
    view: &AccountView,
    layout: &RiskLayout,
    record: &ExecutionRecord,
    location: Location,
    c: Contribution,
) -> Result<()> {
    let (_, cell) = read_cell(view, layout, record.shard, location)?;
    cell.state()
        .remove(c, record.cohort_generation)
        .map_err(Cohort::error)?;
    Ok(())
}
/// Commit the net change once for each distinct physical cell.
pub(crate) fn apply_cell(
    view: &mut AccountView,
    layout: &RiskLayout,
    shard: u16,
    location: Location,
    changes: &[MemberChange],
) -> Result<u64> {
    use anchor_lang::BorshConfig;
    require!(view.is_writable(), Fault::MissingPreparedPage);
    let (mut page, old) = read_cell(view, layout, shard, location)?;
    let mut bytes = view.try_borrow_mut()?;
    let (header_bytes, cells) = bytes.split_at_mut(8 + RiskTickPage::INIT_SPACE);
    let start = usize::from(location.offset) * CELL_BYTES;
    let next = Cohort::from_state(
        old.state()
            .apply(changes, layout.cohort_base_cap)
            .map_err(Cohort::error)?,
    );
    page.occupied = next
        .state()
        .occupancy(page.occupied, location.offset)
        .map_err(|_| Fault::RiskLayout)?;
    #[cfg(feature = "local-cohort-pages")]
    {
        let at = TICKS * CELL_BYTES + usize::from(location.offset) * 8;
        let whole_bytes = &mut cells[at..at + 8];
        let prior = rivalt_v03_core::receipt::CohortCash {
            whole_atoms: u64::from_le_bytes(
                (&*whole_bytes).try_into().map_err(|_| Fault::RiskLayout)?,
            ),
            units: i128::try_from(old.cash).map_err(|_| Fault::Arithmetic)?,
        };
        let after = prior
            .after_movements(old.members, next.members, changes)
            .map_err(|_| Fault::Backing)?;
        require!(
            u128::try_from(after.units).ok() == Some(next.cash),
            Fault::Backing
        );
        whole_bytes.copy_from_slice(&after.whole_atoms.to_le_bytes());
    }
    let cell = &mut cells[start..start + CELL_BYTES];
    <Cohort as SchemaWrite<BorshConfig>>::write(cell, &next).map_err(|_| Fault::RiskLayout)?;
    <RiskTickPage as SchemaWrite<BorshConfig>>::write(&mut header_bytes[8..], &page)
        .map_err(|_| Fault::RiskLayout)?;
    Ok(next.generation)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn signed_cells_conserve_members_and_cash_and_fence_stale_generations() {
        for side in [-1, 1] {
            let a = Contribution {
                q: side * 3,
                w: 12,
                cash: 10,
            };
            let b = Contribution {
                q: side * 2,
                w: -20,
                cash: 30,
            };
            assert!(Cohort {
                w: 1,
                ..Default::default()
            }
            .update(a, true, 5, 0)
            .is_err());
            let first = Cohort::default().update(a, true, 5, 0).unwrap();
            assert!(first.update(b, true, 4, 0).is_err());
            let both = first.update(b, true, 5, 0).unwrap();
            assert_eq!(
                (both.members, both.q, both.w, both.cash),
                (2, side * 5, -8, 40)
            );
            assert!(both.update(a, false, 5, 2).is_err());
            assert_eq!(both.update(b, false, 5, 1).unwrap(), first);
            let empty = first.update(a, false, 5, 1).unwrap();
            let reused = empty.update(a, true, 5, 0).unwrap();
            assert_eq!(reused.generation, 2);
            assert!(reused.update(a, false, 5, 1).is_err());
            assert_eq!(
                empty,
                Cohort {
                    generation: 1,
                    ..Default::default()
                }
            );
        }
    }
}
