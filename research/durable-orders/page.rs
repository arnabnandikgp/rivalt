//! Experiment only. These pages cannot be mixed with existing order accounts.
use super::*;
use anchor_lang::AccountDeserialize;
#[cfg(feature = "sokoban-page")]
use sokoban::{HashTable, NodeAllocatorMap};

pub(super) const WIDTH: usize = 16;
pub(super) const PAGES: u64 = 4;
type Row = [[u8; 14]; 28]; // 390 Borsh bytes including discriminator, padded to 392
const HEADER: usize = 8 + OrderPage::INIT_SPACE;
#[cfg(feature = "sokoban-page")]
type Body = HashTable<u64, Row, WIDTH, WIDTH>;
#[cfg(not(feature = "sokoban-page"))]
type Body = [Row; WIDTH];
pub(super) const SPACE: usize = HEADER + core::mem::size_of::<Body>();
const _: () = assert!(HEADER == 88 && 8 + RestingOrder::INIT_SPACE == 390);

fn location(id: u64) -> Result<(u64, usize)> {
    let zero = id.checked_sub(1).ok_or(Fault::SignedOrder)?;
    Ok((zero / WIDTH as u64 % PAGES, zero as usize % WIDTH))
}

fn pda(margin: Address, financial: Address, number: u64) -> Address {
    key(&[
        b"bench-orders",
        margin.as_ref(),
        financial.as_ref(),
        &number.to_le_bytes(),
    ])
}

pub(super) fn address(margin: Address, financial: Address, id: u64) -> Result<Address> {
    Ok(pda(margin, financial, location(id)?.0))
}

pub(super) fn header(v: &AccountView) -> Result<OrderPage> {
    require!(v.owner() == &ID && !v.executable(), Fault::Version);
    let data = v.try_borrow()?;
    require!(data.len() == SPACE, Fault::Version);
    let h = OrderPage::try_deserialize(&mut &data[..HEADER]).map_err(|_| Fault::Version)?;
    require!(
        h.number < PAGES
            && h.active >> WIDTH == 0
            && v.address() == &pda(h.margin, h.financial, h.number),
        Fault::SignedOrder
    );
    Ok(h)
}

pub(super) fn read(v: &AccountView, h: &OrderPage, slot: usize) -> Result<Option<RestingOrder>> {
    let data = v.try_borrow()?;
    let body: &Body = bytemuck::try_from_bytes(&data[HEADER..]).map_err(|_| Fault::Version)?;
    #[cfg(feature = "sokoban-page")]
    let row = body.get(&(slot as u64));
    #[cfg(not(feature = "sokoban-page"))]
    let row = body.get(slot).filter(|r| r[0][..8] != [0; 8]);
    let live = h.active & (1 << slot) != 0;
    let Some(row) = row else {
        require!(!live, Fault::Obligation);
        return Ok(None);
    };
    let order =
        RestingOrder::try_deserialize(&mut bytemuck::bytes_of(row)).map_err(|_| Fault::Version)?;
    require!(
        order.margin == h.margin
            && order.financial == h.financial
            && order.version == VERSION
            && (order.status == 1) == live
            && location(order.id)? == (h.number, slot),
        Fault::SignedOrder
    );
    Ok(Some(order))
}

#[inline(never)]
pub(super) fn load(
    v: &AccountView,
    margin: Address,
    financial: Address,
    id: u64,
    create: bool,
) -> Result<RestingOrder> {
    let (number, slot) = location(id)?;
    let h = header(v)?;
    require!(
        h.margin == margin && h.financial == financial && number == h.number,
        Fault::SignedOrder
    );
    if let Some(order) = read(v, &h, slot)? {
        if order.id == id {
            return Ok(order);
        }
        require!(order.status > 1 && order.id < id, Fault::SignedOrder);
    }
    require!(create, Fault::SignedOrder);
    Ok(RestingOrder {
        version: VERSION,
        id,
        margin,
        financial,
        ..Default::default()
    })
}

// The index was authenticated by load/plan_adl_orders in this same instruction.
#[inline(never)]
pub(super) fn write(mut v: AccountView, order: &RestingOrder) -> Result<()> {
    require!(
        v.owner() == &ID && !v.executable() && v.is_writable(),
        Fault::Version
    );
    let (_, slot) = location(order.id)?;
    let mut data = v.try_borrow_mut()?;
    require!(data.len() == SPACE, Fault::Version);
    let mask = 1u8 << (slot % 8);
    if order.status == 1 {
        data[80 + slot / 8] |= mask;
    } else {
        data[80 + slot / 8] &= !mask;
    }
    let body: &mut Body =
        bytemuck::try_from_bytes_mut(&mut data[HEADER..]).map_err(|_| Fault::Version)?;
    #[cfg(feature = "sokoban-page")]
    let row = {
        let k = slot as u64;
        if !body.contains(&k) {
            if body.len() == 0 {
                body.initialize();
            }
            body.insert(k, Default::default()).ok_or(Fault::Capacity)?;
        }
        body.get_mut(&k).ok_or(Fault::Capacity)?
    };
    #[cfg(not(feature = "sokoban-page"))]
    let row = &mut body[slot];
    let bytes = bytemuck::bytes_of_mut(row);
    bytes.fill(0);
    bytes[..8].copy_from_slice(RestingOrder::DISCRIMINATOR);
    <RestingOrder as SchemaWrite<anchor_lang::BorshConfig>>::write(&mut bytes[8..], order)
        .map_err(|_| Fault::Version.into())
}
