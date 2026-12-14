//! One isolated ordinary trader root and one position, derived from the immutable mandate.
use super::*;
use rivalt_vault_common::layout::{
    domain, isolated, margin, marketriskentry as risk, marketstate, slot,
};
pub fn field<const N: usize>(b: &[u8], i: usize) -> Result<[u8; N]> {
    b.get(i..i + N).and_then(|d| d.try_into().ok()).ok_or(BAD)
}
fn clearing_data<'a>(
    a: &'a AccountView,
    disc: [u8; 8],
) -> Result<pinocchio::account::Ref<'a, [u8]>> {
    if !a.owned_by(&CLEARING) {
        return Err(BAD);
    }
    let d = a.try_borrow()?;
    if field(&d, 0)? != disc || d.get(8) != Some(&7) {
        return Err(BAD);
    }
    Ok(d)
}
pub fn mint(d: &AccountView) -> Result<Key> {
    if d.address().to_bytes() != derive(&CLEARING, &[b"domain", &[0, 0]]) {
        return Err(BAD);
    }
    field(&clearing_data(d, domain::DISC)?, domain::MINT)
}
pub fn lot_mark(s: &State, r: &AccountView, st: &AccountView, clock: &Clock) -> Result<u128> {
    let mid = s.mid.to_le_bytes();
    if r.address().to_bytes() != derive(&CLEARING, &[b"risk_snap", &[0, 0], &mid])
        || st.address().to_bytes() != derive(&CLEARING, &[b"mstate", &mid])
    {
        return Err(BAD);
    }
    let d = clearing_data(r, risk::DISC)?;
    let state = clearing_data(st, marketstate::DISC)?;
    let mark = u128::try_from(i128::from_le_bytes(field(&d, risk::PRICE)?)).map_err(|_| BAD)?;
    if field::<32>(&d, risk::DOMAIN)? != s.domain
        || field::<32>(&d, risk::MARKET)? != s.market
        || field::<32>(&state, marketstate::MARKET)? != s.market
        || field::<8>(&state, marketstate::REVISION)? != field(&d, risk::CONFIG_REVISION)?
        || d[risk::PROFILE] != 2
        || mark == 0
        || !matches!(
            clock
                .slot
                .checked_sub(u64::from_le_bytes(field(&d, risk::PUBLISH_SLOT)?)),
            Some(0..=32)
        )
        || !matches!(
            clock
                .unix_timestamp
                .checked_sub(i64::from_le_bytes(field(&d, risk::PUBLISH_TIME)?)),
            Some(0..=15)
        )
        || clock.unix_timestamp >= i64::from_le_bytes(field(&d, risk::NEXT_FUNDING_TIME)?)
        || u128::from_le_bytes(field(&d, risk::CONFIDENCE)?) > mark / 100
    {
        return Err(BAD);
    }
    Ok(mark)
}
pub struct Financial {
    pub q: i64,
    pub free: bool,
    pub empty: bool,
}
fn absent(a: &AccountView) -> bool {
    a.data_len() == 0 && a.owned_by(&Address::new_from_array([0; 32]))
}
pub fn position(
    s: &State,
    owner: &Address,
    root: &AccountView,
    pos: &AccountView,
) -> Result<Financial> {
    if root.address().to_bytes() != s.root || pos.address().to_bytes() != s.position {
        return Err(BAD);
    }
    if absent(root) {
        return if absent(pos) {
            Ok(Financial {
                q: 0,
                free: true,
                empty: true,
            })
        } else {
            Err(BAD)
        };
    }
    let m = clearing_data(root, margin::DISC)?;
    if field::<32>(&m, margin::DOMAIN)? != s.domain
        || field::<32>(&m, margin::OWNER)? != owner.to_bytes()
        || m[margin::MODE] != 0
        || m[margin::KIND] != 0
        || field::<4>(&m, margin::SLOTS)? != [0; 4]
        || field::<8>(&m, margin::SLOTS + 4)? != [0; 8]
    {
        return Err(BAD);
    }
    let reserved = u64::from_le_bytes(field(&m, margin::RESERVED)?);
    let children = u16::from_le_bytes(field(&m, margin::CHILDREN)?);
    if absent(pos) {
        return if children == 0 {
            Ok(Financial {
                q: 0,
                free: reserved == 0,
                empty: reserved == 0 && field::<8>(&m, margin::CASH)? == [0; 8],
            })
        } else {
            Err(BAD)
        };
    }
    let p = clearing_data(pos, isolated::DISC)?;
    if field::<32>(&p, isolated::MARGIN)? != s.root
        || field::<2>(&p, isolated::SUB_ID)? != [0; 2]
        || children != u16::from(p[isolated::CLOSED] == 0)
    {
        return Err(BAD);
    }
    let c = &p[isolated::CORE..];
    if field::<4>(c, slot::MARKET)? != s.mid.to_le_bytes() {
        return Err(BAD);
    }
    let q = i64::from_le_bytes(field(c, slot::Q)?);
    let free = q == 0
        && reserved == 0
        && field::<8>(c, slot::RESERVATIONS)? == [0; 8]
        && field::<4>(c, slot::OPEN_ORDERS)? == [0; 4]
        && field::<16>(c, slot::CHECKPOINT)? == [0; 16]
        && field::<16>(c, slot::BASIS)? == [0; 16]
        && i128::from_le_bytes(field(c, slot::TRADING)?) >= 0
        && i128::from_le_bytes(field(c, slot::FUNDING)?) >= 0;
    let empty = free
        && field::<8>(&m, margin::CASH)? == [0; 8]
        && field::<8>(&p, isolated::CASH)? == [0; 8]
        && field::<8>(&p, isolated::FUNDED_REMAINDER)? == [0; 8]
        && field::<16>(c, slot::TRADING)? == [0; 16]
        && field::<16>(c, slot::FUNDING)? == [0; 16];
    Ok(Financial { q, free, empty })
}

pub fn residual_discharged(s: &State, owner: &Address, a: &AccountView) -> Result<bool> {
    use rivalt_vault_common::layout::traderresidualbalance as r;
    if a.address().to_bytes()
        != derive(
            &CLEARING,
            &[b"trader_residual", &s.domain, owner.as_ref(), &[0, 0]],
        )
    {
        return Err(BAD);
    }
    if absent(a) {
        return Ok(true);
    }
    let d = clearing_data(a, r::DISC)?;
    if field::<32>(&d, r::DOMAIN)? != s.domain || field::<32>(&d, r::OWNER)? != owner.to_bytes() {
        return Err(BAD);
    }
    Ok(field::<16>(&d, r::UNITS)? == [0; 16])
}
