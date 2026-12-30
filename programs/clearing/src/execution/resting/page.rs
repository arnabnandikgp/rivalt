//! Versioned, position-local order storage. No financial state lives in the header.
//! Rows use the original Borsh codec with its discriminator and zero-filled tail.
use super::*;
use anchor_lang::AccountDeserialize;

pub(super) const WIDTH: usize = 16;
const PAGES: u8 = 2;
pub(super) const CAP: u32 = WIDTH as u32 * PAGES as u32;
const LOCATION_BITS: u32 = 6;
const FORMAT: u8 = 1;
const HEADER: usize = 8 + OrderPage::INIT_SPACE;
const ROW: usize = 8 + RestingOrder::INIT_SPACE;
const SPACE: usize = HEADER + WIDTH * ROW;
const _: () = assert!(HEADER == 109 && ROW == 390 && CAP <= 1 << LOCATION_BITS);

#[account(borsh)]
#[derive(InitSpace)]
pub struct OrderPage {
    pub format: u8,
    pub bump: u8,
    pub margin: Address,
    pub financial: Address,
    pub payer: Address,
    pub number: u8,
    pub active: u16,
}

#[derive(Accounts)]
#[instruction(number:u8)]
pub struct InitializeOrderPage {
    #[account(mut)]
    pub signer: Signer,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,
        constraint=margin.version==VERSION && margin.mode==0 && margin.kind==0 && margin.closed==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"iso",margin.address().as_ref(),&position.core.market.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,
        constraint=position.version==VERSION && position.margin==*margin.address() && position.closed==0 @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(init,payer=signer,space=SPACE,seeds=[b"orders_v1",margin.address().as_ref(),position.address().as_ref(),&[number]],bump)]
    pub page: BorshAccount<OrderPage>,
    pub system_program: Program<System>,
}

pub(crate) fn initialize_page(ctx: &mut Context<InitializeOrderPage>, number: u8) -> Result<()> {
    top_level()?;
    let others = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    require!(number < PAGES, Fault::Capacity);
    require!(
        authorized(&c.margin, *c.signer.address(), orders::now()?.time, TRADE),
        Fault::Authority
    );
    // The first page requires a drained legacy book. Any live obligations when
    // adding a page must be completely explained by the other packed page(s).
    let margin = *c.margin.address();
    let financial = *c.position.address();
    let mut count = 0;
    let mut held = 0u64;
    require!(others.views.len() < PAGES as usize, Fault::ExtraAccount);
    for view in &others.views {
        let h = header(view)?;
        require!(
            h.margin == margin && h.financial == financial && h.number != number,
            Fault::SignedOrder
        );
        for slot in slots(h.active) {
            let order = read(view, &h, slot)?.ok_or(Fault::Obligation)?;
            let reserve = order.active()?.held().map_err(|_| Fault::Arithmetic)?;
            held = held.checked_add(reserve).ok_or(Fault::Arithmetic)?;
            count += 1;
        }
    }
    require!(
        count == c.position.core.order_count() && held == c.position.core.reservations,
        Fault::Obligation
    );
    c.page.format = FORMAT;
    c.page.bump = ctx.bumps.page;
    c.page.margin = margin;
    c.page.financial = financial;
    c.page.number = number;
    c.page.payer = *c.signer.address();
    c.page.active = 0;
    Ok(())
}

#[derive(Accounts)]
pub struct CloseOrderPage {
    #[account(mut)]
    pub payer: Signer,
    #[account(mut,close=payer,seeds=[b"orders_v1",page.margin.as_ref(),page.financial.as_ref(),&[page.number]],bump=page.bump,
        constraint=page.format==FORMAT && page.payer==*payer.address() @ Fault::Authority)]
    pub page: BorshAccount<OrderPage>,
}

pub(crate) fn close_page(ctx: &mut Context<CloseOrderPage>) -> Result<()> {
    top_level()?;
    require!(ctx.accounts.page.active == 0, Fault::Obligation);
    Ok(())
}

pub(super) fn slots(mut mask: u16) -> impl Iterator<Item = usize> {
    core::iter::from_fn(move || {
        if mask == 0 {
            return None;
        }
        let i = mask.trailing_zeros() as usize;
        mask &= mask - 1;
        Some(i)
    })
}

fn location(id: u64) -> Result<(u8, usize)> {
    let index = (id & ((1 << LOCATION_BITS) - 1)) as usize;
    require!(
        id >> LOCATION_BITS != 0 && index < CAP as usize,
        Fault::SignedOrder
    );
    Ok(((index / WIDTH) as u8, index % WIDTH))
}

pub(super) fn address(margin: Address, financial: Address, id: u64) -> Result<Address> {
    let (number, _) = location(id)?;
    Ok(key(&[
        b"orders_v1",
        margin.as_ref(),
        financial.as_ref(),
        &[number],
    ]))
}

pub(super) fn header(view: &AccountView) -> Result<OrderPage> {
    require!(view.owner() == &ID && !view.executable(), Fault::Version);
    let data = view.try_borrow()?;
    require!(data.len() == SPACE, Fault::Version);
    let h = OrderPage::try_deserialize(&mut &data[..HEADER]).map_err(|_| Fault::Version)?;
    let (pda, bump) = find_program_address(
        &[
            b"orders_v1",
            h.margin.as_ref(),
            h.financial.as_ref(),
            &[h.number],
        ],
        &ID,
    );
    require!(
        h.format == FORMAT && h.number < PAGES && *view.address() == pda && h.bump == bump,
        Fault::SignedOrder
    );
    Ok(h)
}

pub(super) fn read(view: &AccountView, h: &OrderPage, slot: usize) -> Result<Option<RestingOrder>> {
    require!(slot < WIDTH, Fault::SignedOrder);
    let data = view.try_borrow()?;
    let start = HEADER + slot * ROW;
    let mut row = &data[start..start + ROW];
    let live = h.active & (1 << slot) != 0;
    if row[..8] == [0; 8] {
        require!(!live && row.iter().all(|&b| b == 0), Fault::Obligation);
        return Ok(None);
    }
    let order = RestingOrder::try_deserialize(&mut row).map_err(|_| Fault::Version)?;
    require!(
        order.margin == h.margin
            && order.financial == h.financial
            && order.version == VERSION
            && order.bump == h.bump
            && (1..=4).contains(&order.status)
            && (order.status == 1) == live
            && location(order.id)? == (h.number, slot),
        Fault::SignedOrder
    );
    Ok(Some(order))
}

#[inline(never)]
pub(super) fn load(
    view: &AccountView,
    margin: Address,
    financial: Address,
    id: u64,
    create: bool,
) -> Result<RestingOrder> {
    let (number, slot) = location(id)?;
    let h = header(view)?;
    require!(
        h.margin == margin && h.financial == financial && number == h.number,
        Fault::SignedOrder
    );
    if let Some(order) = read(view, &h, slot)? {
        if !create {
            require!(order.id == id, Fault::SignedOrder);
            return Ok(order);
        }
        require!(order.status != 1, Fault::Capacity);
        require!(order.id < id, Fault::SignedOrder);
    }
    require!(create, Fault::SignedOrder);
    Ok(RestingOrder {
        version: VERSION,
        bump: h.bump,
        id,
        margin,
        financial,
        ..Default::default()
    })
}

pub(super) fn check_creation(
    a: &mut Accounts,
    margin: Address,
    sequence: u64,
    id: u64,
) -> Result<()> {
    // Every placement increments the persistent margin sequence. It survives
    // empty-page reclamation and is shared across every market and subaccount.
    require!(
        sequence > 0 && id >> LOCATION_BITS == sequence,
        Fault::SignedOrder
    );
    // Legacy IDs were arbitrary u64s. Keep the existing margin-scoped history
    // unique even for a previously prepared, never activated individual order.
    let legacy = key(&[b"resting", margin.as_ref(), &id.to_le_bytes()]);
    let i = a.witness(legacy, Fault::SignedOrder)?;
    require!(a.views[i].owner() != &ID, Fault::SignedOrder);
    Ok(())
}

// Only called for a row previously authenticated by load or plan_adl_orders in this instruction.
#[inline(never)]
pub(super) fn write(mut view: AccountView, order: &RestingOrder) -> Result<()> {
    require!(
        view.is_writable() && view.owner() == &ID && !view.executable(),
        Fault::Version
    );
    let (_, slot) = location(order.id)?;
    let mut data = view.try_borrow_mut()?;
    require!(data.len() == SPACE, Fault::Version);
    let flag = 1u8 << (slot % 8);
    let byte = &mut data[HEADER - 2 + slot / 8];
    if order.status == 1 {
        *byte |= flag;
    } else {
        *byte &= !flag;
    }
    let start = HEADER + slot * ROW;
    let row = &mut data[start..start + ROW];
    row.fill(0);
    row[..8].copy_from_slice(RestingOrder::DISCRIMINATOR);
    <RestingOrder as SchemaWrite<anchor_lang::BorshConfig>>::write(&mut row[8..], order)
        .map_err(|_| Fault::Version.into())
}
