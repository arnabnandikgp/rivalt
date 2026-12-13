use super::*;

pub(crate) const MAKER_UNWIND_DELEGATE: u8 = 8;
use anchor_lang::solana_program::instruction::{AccountMeta, Instruction};
use anchor_lang::solana_program::program::invoke_signed;
use anchor_lang::{BorshConfig, BORSH_CONFIG};
use maker_interface::canonical::LiquidityShape;
use rivalt_v03_maker::{Book, Price};
use solana_sha256_hasher::hash;

pub const MAKER_A: Address =
    Address::from_str_const("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU");
pub const MAKER_B: Address =
    Address::from_str_const("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe");
const LOADER: Address = Address::from_str_const("BPFLoaderUpgradeab1e11111111111111111111111");

#[account(borsh)]
#[derive(InitSpace)]
pub struct MakerRegistration {
    pub version: u8,
    pub bump: u8,
    pub id: u32,
    pub domain: Address,
    pub owner: Address,
    pub margin: Address,
    pub producer: Address,
    pub program_data: Address,
    pub approved_hash: [u8; 32],
    pub authority_epoch: u64,
    pub active: u8,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct MakerLane {
    pub version: u8,
    pub bump: u8,
    pub registration: Address,
    pub market: u32,
    pub position: Address,
    pub book: Address,
    pub price: Address,
    pub base_limit: u64,
    pub reserved_base: u64,
    pub depth_epoch: u64,
    pub sequence: u64,
    pub consumed_bid: u64,
    pub consumed_ask: u64,
    pub active: u8,
}
/// Exclusive base budgets are distributed here. Ordinary fills need only the lane.
#[account(borsh)]
#[derive(InitSpace)]
pub struct ExposureBudget {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub maximum: u64,
    pub maker_stress_bps: u16,
    pub risk_revision: u64,
    pub assigned: u64,
    pub sequence: u64,
}

#[derive(Accounts)]
pub struct CreateExposureBudget {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=governance,space=8+ExposureBudget::INIT_SPACE,seeds=[b"exposure_cap",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub budget: BorshAccount<ExposureBudget>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct ConfigureExposureBudget {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"exposure_cap",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,has_one=market,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
}

#[derive(Accounts)]
#[instruction(id:u32)]
pub struct EnrollMaker {
    pub governance: Signer,
    #[account(mut)]
    pub owner: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(init,payer=owner,space=8+Margin::INIT_SPACE,seeds=[b"margin",owner.address().as_ref(),&id.to_le_bytes()],bump)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=owner,space=8+MakerRegistration::INIT_SPACE,seeds=[b"maker",&id.to_le_bytes()],bump)]
    pub registration: BorshAccount<MakerRegistration>,
    /// CHECK: exact local allowlist, executable loader header and linked ProgramData below.
    pub producer: UncheckedAccount,
    /// CHECK: authenticated against the upgradeable-loader program header and signed hash.
    pub program_data: UncheckedAccount,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct OpenMakerLane {
    pub governance: Signer,
    #[account(mut)]
    pub owner: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,has_one=margin,has_one=producer,has_one=program_data,
        constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&registration.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.kind==1 && margin.mode==0 && margin.closed==0 && margin.domain==registration.domain @ Fault::MakerBinding)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.domain==margin.domain && market.version==VERSION @ Fault::Market)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"exposure_cap",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,has_one=market,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
    #[account(init,payer=owner,space=8+Isolated::INIT_SPACE,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub position: BorshAccount<Isolated>,
    #[account(init,payer=owner,space=8+MakerLane::INIT_SPACE,seeds=[b"maker_cap",&registration.id.to_le_bytes(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub lane: BorshAccount<MakerLane>,
    /// CHECK: exact registration, loader identity and digest.
    pub producer: UncheckedAccount,
    /// CHECK: canonical ProgramData proven from the executable header.
    pub program_data: UncheckedAccount,
    /// CHECK: pinned producer, owner, PDA, discriminator, size, domain and capital below.
    pub book: UncheckedAccount,
    /// CHECK: pinned producer, canonical PDA, book and live structural epoch below.
    pub price: UncheckedAccount,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct RetireLane {
    pub owner: Signer,
    #[account(mut,seeds=[b"exposure_cap",&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,has_one=margin,
        constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&registration.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.kind==1 && margin.closed==0 && margin.domain==registration.domain @ Fault::MakerBinding)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,
        has_one=registration,has_one=position,constraint=lane.version==VERSION && (lane.active==1 || (cfg!(feature="local-unified") && lane.active==2)) @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=position.bump,has_one=margin,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==lane.market @ Fault::MakerBinding)]
    pub position: BorshAccount<Isolated>,
}
#[derive(Accounts)]
pub struct AdjustMakerCapital {
    pub owner: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,has_one=domain,has_one=margin,
        constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&registration.id.to_le_bytes()],bump=margin.bump,has_one=owner,has_one=domain,
        constraint=margin.version==VERSION && margin.kind==1 && margin.mode==0 && margin.home_shard==0 && margin.clear() @ Fault::MakerBinding)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,
        has_one=registration,has_one=position,constraint=lane.version==VERSION && lane.active==1 @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=position.bump,has_one=margin,
        constraint=position.version==VERSION && position.closed==0 && position.core.market==lane.market && position.sub_id==0 @ Fault::MakerBinding)]
    pub position: BorshAccount<Isolated>,
    #[account(seeds=[b"exposure_cap",&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
    #[account(seeds=[b"risk_layout",&lane.market.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==lane.market @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,
        constraint=record.version==VERSION && record.cross==0 && record.market==lane.market && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
}
#[derive(Accounts)]
pub struct RetireMaker {
    pub owner: Signer,
    #[account(mut,seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=margin,has_one=owner,
        constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&registration.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.kind==1 && margin.closed==0 && margin.domain==registration.domain @ Fault::MakerBinding)]
    pub margin: Box<BorshAccount<Margin>>,
}
pub(crate) fn code_digest(producer: &AccountView, data: &AccountView) -> Result<[u8; 32]> {
    require!(
        [MAKER_A, MAKER_B].contains(producer.address())
            && producer.executable()
            && *producer.owner() == LOADER
            && *data.owner() == LOADER
            && !data.executable(),
        Fault::MakerBinding
    );
    let header = producer.try_borrow()?;
    require!(
        header.len() == 36
            && header[..4] == [2, 0, 0, 0]
            && header[4..] == *data.address().as_ref(),
        Fault::MakerBinding
    );
    let bytes = data.try_borrow()?;
    require!(
        bytes.len() > 45 && bytes.len() <= 1_048_576 && bytes[..4] == [3, 0, 0, 0],
        Fault::MakerBinding
    );
    Ok(hash(&bytes).to_bytes())
}

fn read_published<T: Discriminator + Space + for<'a> SchemaRead<'a, BorshConfig, Dst = T>>(
    account: &AccountView,
    program: Address,
    expected: Address,
    writable: bool,
) -> Result<T> {
    require!(
        *account.address() == expected
            && *account.owner() == program
            && !account.executable()
            && account.is_writable() == writable,
        Fault::MakerBinding
    );
    let bytes = account.try_borrow()?;
    require!(
        bytes.len() == 8 + T::INIT_SPACE && bytes[..8] == *T::DISCRIMINATOR,
        Fault::MakerBinding
    );
    anchor_lang::wincode::config::deserialize(&bytes[8..], BORSH_CONFIG)
        .map_err(|_| Fault::MakerBinding.into())
}

pub(crate) fn read_book(
    reg: &MakerRegistration,
    market: Address,
    capital: Address,
    book_info: &AccountView,
    price_info: &AccountView,
) -> Result<(Book, Price)> {
    let (key, bump) = find_program_address(
        &[b"book", reg.owner.as_ref(), capital.as_ref()],
        &reg.producer,
    );
    let (price_key, price_bump) = find_program_address(&[b"price", key.as_ref()], &reg.producer);
    let book: Book = read_published(book_info, reg.producer, key, false)?;
    let price: Price = read_published(price_info, reg.producer, price_key, false)?;
    require!(
        book.version == rivalt_v03_maker::VERSION
            && book.bump == bump
            && book.owner == reg.owner
            && book.capital == capital
            && book.domain == reg.domain
            && book.market == market
            && book.id == reg.id
            && price.version == rivalt_v03_maker::VERSION
            && price.bump == price_bump
            && price.book == key,
        Fault::MakerBinding
    );
    Ok((book, price))
}
pub(super) fn enroll(
    ctx: &mut Context<EnrollMaker>,
    id: u32,
    approved_hash: [u8; 32],
) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        code_digest(a.producer.account(), a.program_data.account())? == approved_hash,
        Fault::MakerUpgrade
    );
    let m = &mut a.margin;
    m.version = VERSION;
    m.bump = ctx.bumps.margin;
    m.domain = *a.domain.address();
    m.owner = *a.owner.address();
    m.id = id;
    m.kind = 1;
    m.mode = 0;
    m.sequence = 1;
    let r = &mut a.registration;
    r.version = VERSION;
    r.bump = ctx.bumps.registration;
    r.id = id;
    r.domain = m.domain;
    r.owner = m.owner;
    r.margin = *m.address();
    r.producer = *a.producer.address();
    r.program_data = *a.program_data.address();
    r.approved_hash = approved_hash;
    r.authority_epoch = 1;
    r.active = 1;
    Ok(())
}
pub(super) fn open(ctx: &mut Context<OpenMakerLane>, amount: u64, base_limit: u64) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        code_digest(a.producer.account(), a.program_data.account())?
            == a.registration.approved_hash,
        Fault::MakerUpgrade
    );
    require!(
        base_limit > 0 && i128::from(base_limit) <= rivalt_v03_core::MAX_LOTS,
        Fault::Amount
    );
    a.budget.assign(base_limit)?;
    let (book, price) = read_book(
        &a.registration,
        *a.market.address(),
        *a.position.address(),
        a.book.account(),
        a.price.account(),
    )?;
    require!(
        price.sequence > 0 && book.structural_epoch == price.structural_epoch,
        Fault::MakerBinding
    );
    let l = &mut a.lane;
    let ip = &mut a.position;
    let m = &mut a.margin;
    move_atoms(&mut m.cash, &mut ip.cash, amount)?;
    m.children = m.children.checked_add(1).ok_or(Fault::Capacity)?;
    advance(&mut m.sequence)?;
    ip.version = VERSION;
    ip.bump = ctx.bumps.position;
    ip.margin = *m.address();
    ip.core.market = a.market.id;
    ip.core.generation = 1;
    l.version = VERSION;
    l.bump = ctx.bumps.lane;
    l.registration = *a.registration.address();
    l.market = a.market.id;
    l.position = *ip.address();
    l.book = *a.book.address();
    l.price = *a.price.address();
    l.base_limit = base_limit;
    l.active = 1;
    l.depth_epoch = 1;
    l.sequence = 1;
    record_movement(
        2,
        m.domain,
        m.owner,
        *m.address(),
        *ip.address(),
        amount,
        m.cash,
        ip.cash,
        m.sequence,
    )?;
    record_budget(m.domain, l, &a.budget, ip.cash)
}
pub(super) fn retire(ctx: &mut Context<RetireLane>, keep_claim: bool) -> Result<()> {
    let remaining = ctx.remaining_accounts()?;
    let a = &mut ctx.accounts;
    let m = &mut a.margin;
    let l = &mut a.lane;
    let ip = &mut a.position;
    require!(
        l.reserved_base == 0 && m.active_session() == 0,
        Fault::Obligation
    );
    if keep_claim {
        require!(
            ip.core.flat_without_liabilities()
                && (ip.core.trading > 0 || ip.core.funding > 0)
                && (l.active == 1 || ip.cash > 0 || ip.fraction() > 0),
            Fault::Obligation
        );
    } else {
        require!(ip.core.clear(), Fault::Obligation);
    }
    execution::takeover::release_fraction(remaining, ip, m, keep_claim)?;
    let amount = ip.cash;
    if amount > 0 {
        move_atoms(&mut ip.cash, &mut m.cash, amount)?;
    }
    if l.active == 1 {
        a.budget.release(l.base_limit)?;
    }
    if keep_claim {
        // A claim-only lane cannot quote, receive inventory or be used as an initiator.
        l.active = 2;
        l.base_limit = 0;
    } else {
        m.children = m.children.checked_sub(1).ok_or(Fault::Arithmetic)?;
        l.active = 0;
        ip.closed = 1;
        advance(&mut ip.core.generation)?;
    }
    advance(&mut m.sequence)?;
    advance(&mut l.depth_epoch)?;
    advance(&mut l.sequence)?;
    if amount > 0 {
        record_movement(
            2,
            m.domain,
            m.owner,
            *ip.address(),
            *m.address(),
            amount,
            ip.cash,
            m.cash,
            m.sequence,
        )?;
    }
    record_budget(m.domain, l, &a.budget, ip.cash)
}
pub(super) fn retire_root(ctx: &mut Context<RetireMaker>) -> Result<()> {
    let m = &mut ctx.accounts.margin;
    let r = &mut ctx.accounts.registration;
    require!(
        m.clear() && m.cash == 0 && m.children == 0,
        Fault::Obligation
    );
    m.closed = 1;
    advance(&mut m.sequence)?;
    r.active = 0;
    advance(&mut r.authority_epoch)
}

#[derive(Accounts)]
pub struct ManageMakerLane {
    pub owner: Signer,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,has_one=producer,has_one=program_data,
        constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(mut,seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,
        has_one=registration,has_one=book,constraint=lane.version==VERSION && lane.active==1 @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    /// CHECK: canonical signer scoped to this capital. Never the collateral signer.
    #[account(seeds=[b"maker_ctrl",lane.position.as_ref()],bump)]
    pub controller: UncheckedAccount,
    /// CHECK: exact approved loader digest and program identity verified before CPI.
    pub producer: UncheckedAccount,
    /// CHECK: exact executable's ProgramData.
    pub program_data: UncheckedAccount,
    /// CHECK: canonical book verified at lane creation, checked again after CPI.
    #[account(mut)]
    pub book: UncheckedAccount,
}

pub(super) fn manage(
    ctx: &mut Context<ManageMakerLane>,
    expected_epoch: u64,
    expected_depth: u64,
    shape: LiquidityShape,
    updater: Address,
    expiry: u64,
) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        code_digest(a.producer.account(), a.program_data.account())?
            == a.registration.approved_hash,
        Fault::MakerUpgrade
    );
    require!(
        a.lane.depth_epoch == expected_depth && a.lane.reserved_base == 0,
        Fault::MakerBinding
    );
    let mut data = hash(b"global:manage").to_bytes()[..8].to_vec();
    let args = (expected_epoch, shape.clone(), updater, expiry);
    <(u64, LiquidityShape, Address, u64) as SchemaWrite<BorshConfig>>::write(&mut data, &args)
        .map_err(|_| ProgramError::InvalidInstructionData)?;
    let signer: &[&[u8]] = &[
        b"maker_ctrl",
        a.lane.position.as_ref(),
        &[ctx.bumps.controller],
    ];
    invoke_signed(
        &Instruction {
            program_id: a.registration.producer,
            accounts: vec![
                AccountMeta::new_readonly(*a.owner.address(), true),
                AccountMeta::new_readonly(*a.controller.address(), true),
                AccountMeta::new(*a.book.address(), false),
            ],
            data,
        },
        &[
            a.owner.to_cpi_handle(),
            a.controller.to_cpi_handle(),
            a.book.try_to_cpi_handle_mut()?.into(),
            a.producer.to_cpi_handle(),
        ],
        &[signer],
    )?;
    let stored: Book =
        read_published(a.book.account(), a.registration.producer, a.lane.book, true)?;
    require!(
        stored.version == rivalt_v03_maker::VERSION
            && stored.owner == a.registration.owner
            && stored.capital == a.lane.position
            && stored.id == a.registration.id
            && stored.domain == a.registration.domain
            && stored.shape == shape
            && stored.structural_epoch == expected_epoch.checked_add(1).ok_or(Fault::Arithmetic)?
            && stored.updater == updater
            && stored.expiry_slot == expiry,
        Fault::MakerBinding
    );
    // Repricing and configuration never replenish already consumed firm depth.
    advance(&mut a.lane.depth_epoch)?;
    advance(&mut a.lane.sequence)
}

impl ExposureBudget {
    pub(crate) fn assign(&mut self, amount: u64) -> Result<()> {
        let used = self.assigned.checked_add(amount).ok_or(Fault::Capacity)?;
        require!(amount > 0 && used <= self.maximum, Fault::Capacity);
        advance(&mut self.sequence)?;
        self.assigned = used;
        Ok(())
    }
    pub(crate) fn release(&mut self, amount: u64) -> Result<()> {
        let left = self.assigned.checked_sub(amount).ok_or(Fault::Arithmetic)?;
        advance(&mut self.sequence)?;
        self.assigned = left;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn lane_allocations_share_one_market_limit() {
        let mut cap = ExposureBudget {
            version: VERSION,
            bump: 0,
            market: Address::default(),
            maximum: 8,
            maker_stress_bps: 200,
            risk_revision: 1,
            assigned: 0,
            sequence: 1,
        };
        cap.assign(5).unwrap();
        assert!(cap.assign(4).is_err());
        assert_eq!((cap.assigned, cap.sequence), (5, 2));
        cap.assign(3).unwrap();
        cap.release(5).unwrap();
        assert!(cap.release(5).is_err());
        assert_eq!((cap.assigned, cap.sequence), (3, 4));
        cap.assign(5).unwrap();
        assert!(cap.assign(u64::MAX).is_err());
        assert_eq!(cap.assigned, 8);
    }
}
