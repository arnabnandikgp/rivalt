//! Jointly authorized backstop capital. Only the canonical isolated position holds the commitment.
use super::*;
use rivalt_v03_core::takeover::ExitNotice;

pub(crate) const BACKSTOP: u8 = 2;

#[account(borsh)]
#[derive(InitSpace)]
pub struct BackstopCapacity {
    pub version: u8,
    pub bump: u8,
    pub margin: Address,
    pub position: Address,
    pub market: u32,
    pub max_abs_base: u64,
    pub reserved_base: u64,
    pub stress_atoms: u64,
    pub cooldown_seconds: i64,
    /// Zero until the owner requests release.
    pub exit_after: i64,
    pub active: u8,
    pub sequence: u64,
}

#[derive(Accounts)]
#[instruction(id:u32)]
pub struct RegisterBackstop {
    pub governance: Signer,
    #[account(mut)]
    pub owner: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"exposure_cap",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,has_one=market,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&source.id.to_le_bytes()],bump=source.bump,has_one=owner,has_one=domain,
        constraint=source.version==VERSION && source.mode==0 && source.kind==0 && source.home_shard==0 && source.clear() @ Fault::Mode)]
    pub source: Box<BorshAccount<Margin>>,
    #[account(init,payer=owner,space=8+Margin::INIT_SPACE,seeds=[b"margin",owner.address().as_ref(),&id.to_le_bytes()],bump)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=owner,space=8+Isolated::INIT_SPACE,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub position: BorshAccount<Isolated>,
    #[account(init,payer=owner,space=8+BackstopCapacity::INIT_SPACE,seeds=[b"backstop_cap",margin.address().as_ref(),&market.id.to_le_bytes()],bump)]
    pub capacity: BorshAccount<BackstopCapacity>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct RequestBackstopExit {
    pub owner: Signer,
    #[account(seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.kind==BACKSTOP && margin.mode==0 && margin.closed==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"backstop_cap",margin.address().as_ref(),&capacity.market.to_le_bytes()],bump=capacity.bump,has_one=margin,
        constraint=capacity.version==VERSION && capacity.active==1 @ Fault::Inactive)]
    pub capacity: BorshAccount<BackstopCapacity>,
}

#[derive(Accounts)]
pub struct ReleaseBackstop {
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.kind==BACKSTOP && margin.mode==0 && margin.closed==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"backstop_cap",margin.address().as_ref(),&capacity.market.to_le_bytes()],bump=capacity.bump,has_one=margin,has_one=position,
        constraint=capacity.version==VERSION && capacity.active==1 @ Fault::Inactive)]
    pub capacity: BorshAccount<BackstopCapacity>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&capacity.market.to_le_bytes(),&0u16.to_le_bytes()],bump=position.bump,has_one=margin,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==capacity.market && position.sub_id==0 @ Fault::Inactive)]
    pub position: BorshAccount<Isolated>,
    #[account(seeds=[b"exec",position.address().as_ref()],bump=record.bump,
        constraint=record.version==VERSION && record.financial==*position.address() && record.domain==margin.domain && record.market==capacity.market && record.cross==0 && record.indexed==0 @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
    #[account(mut,seeds=[b"exposure_cap",&capacity.market.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
}

#[event]
pub struct BackstopChanged {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub capacity: Address,
    pub margin: Address,
    pub position: Address,
    pub owner: Address,
    pub sequence: u64,
    pub active: u8,
    pub max_abs_base: u64,
    pub reserved_base: u64,
    pub stress_atoms: u64,
    pub cooldown_seconds: i64,
    pub exit_after: i64,
}
fn publish(cap: &BorshAccount<BackstopCapacity>, root: &Margin) {
    emit!(BackstopChanged {
        schema: VERSION,
        domain: root.domain,
        market: cap.market,
        capacity: *cap.address(),
        margin: cap.margin,
        position: cap.position,
        owner: root.owner,
        sequence: cap.sequence,
        active: cap.active,
        max_abs_base: cap.max_abs_base,
        reserved_base: cap.reserved_base,
        stress_atoms: cap.stress_atoms,
        cooldown_seconds: cap.cooldown_seconds,
        exit_after: cap.exit_after
    });
}

impl BackstopCapacity {
    pub(crate) fn notice(&self) -> Result<ExitNotice> {
        ExitNotice::from_deadline((self.exit_after != 0).then_some(self.exit_after))
            .map_err(|_| Fault::BackstopNotice.into())
    }
}

pub(crate) fn register(
    ctx: &mut Context<RegisterBackstop>,
    id: u32,
    amount: u64,
    max_abs_base: u64,
    stress_atoms: u64,
    cooldown_seconds: i64,
) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        amount > 0 && stress_atoms <= amount && cooldown_seconds > 0,
        Fault::Amount
    );
    require!(
        max_abs_base > 0 && i128::from(max_abs_base) <= rivalt_v03_core::MAX_LOTS,
        Fault::Capacity
    );
    a.budget.assign(max_abs_base)?;
    let root = &mut a.margin;
    root.version = VERSION;
    root.bump = ctx.bumps.margin;
    root.domain = *a.domain.address();
    root.owner = *a.owner.address();
    root.id = id;
    root.kind = BACKSTOP;
    root.children = 1;
    root.sequence = 1;
    let ip = &mut a.position;
    ip.version = VERSION;
    ip.bump = ctx.bumps.position;
    ip.margin = *root.address();
    ip.core.market = a.market.id;
    ip.core.generation = 1;
    move_atoms(&mut a.source.cash, &mut ip.cash, amount)?;
    advance(&mut a.source.sequence)?;
    let cap = &mut a.capacity;
    cap.version = VERSION;
    cap.bump = ctx.bumps.capacity;
    cap.margin = *root.address();
    cap.position = *ip.address();
    cap.market = a.market.id;
    cap.max_abs_base = max_abs_base;
    cap.stress_atoms = stress_atoms;
    cap.cooldown_seconds = cooldown_seconds;
    cap.active = 1;
    cap.sequence = 1;
    record_movement(
        2,
        root.domain,
        root.owner,
        *a.source.address(),
        *ip.address(),
        amount,
        a.source.cash,
        ip.cash,
        a.source.sequence,
    )?;
    publish(cap, root);
    Ok(())
}

pub(crate) fn request_exit(ctx: &mut Context<RequestBackstopExit>) -> Result<()> {
    let cap = &mut ctx.accounts.capacity;
    cap.exit_after = cap
        .notice()?
        .request(orders::now()?.time, cap.cooldown_seconds)
        .map_err(|_| Fault::BackstopNotice)?
        .effective_at()
        .ok_or(Fault::BackstopNotice)?;
    advance(&mut cap.sequence)?;
    publish(cap, &ctx.accounts.margin);
    Ok(())
}

pub(crate) fn release(ctx: &mut Context<ReleaseBackstop>) -> Result<()> {
    let remaining = ctx.remaining_accounts()?;
    let a = &mut ctx.accounts;
    let cap = &mut a.capacity;
    let root = &mut a.margin;
    let ip = &mut a.position;
    let now = orders::now()?.time;
    let notice = cap.notice()?;
    require!(
        cap.exit_after != 0 && !notice.accepts_new_takeover(now),
        Fault::BackstopNotice
    );
    require!(
        notice
            .can_release(
                now,
                ip.core.financial()?,
                i128::from(cap.reserved_base),
                i128::from(ip.core.reservations)
            )
            .map_err(|_| Fault::Arithmetic)?,
        Fault::Obligation
    );
    takeover::release_fraction(remaining, ip, root, false)?;
    let amount = ip.cash;
    if amount > 0 {
        move_atoms(&mut ip.cash, &mut root.cash, amount)?;
    }
    a.budget.release(cap.max_abs_base)?;
    cap.active = 0;
    advance(&mut cap.sequence)?;
    root.children = root.children.checked_sub(1).ok_or(Fault::Arithmetic)?;
    advance(&mut root.sequence)?;
    ip.closed = 1;
    advance(&mut ip.core.generation)?;
    if amount > 0 {
        record_movement(
            2,
            root.domain,
            root.owner,
            *ip.address(),
            *root.address(),
            amount,
            ip.cash,
            root.cash,
            root.sequence,
        )?;
    }
    publish(cap, root);
    Ok(())
}
