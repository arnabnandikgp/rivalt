//! Authenticated one-market balance sheet for a maker PDA. Never use an RPC/indexer NAV.
use crate::{
    epoch::{Result, BAD},
    State, CLEARING,
};
use pinocchio::{
    sysvars::{clock::Clock, Sysvar},
    AccountView, Address,
};
pub use rivalt_vault_common::layout::*;
pub const UNIT: i128 = 1_000_000_000_000;
pub fn field<const N: usize>(data: &[u8], offset: usize) -> Result<[u8; N]> {
    data.get(offset..offset + N)
        .and_then(|s| s.try_into().ok())
        .ok_or(BAD)
}
fn account_data<'a>(
    a: &'a AccountView,
    disc: [u8; 8],
) -> Result<pinocchio::account::Ref<'a, [u8]>> {
    if !a.owned_by(&CLEARING) {
        return Err(BAD);
    }
    let data = a.try_borrow()?;
    if field(&data, 0)? != disc || data.get(8) != Some(&7) {
        return Err(BAD);
    }
    Ok(data)
}
fn empty(a: &AccountView) -> bool {
    a.data_len() == 0 && a.owned_by(&Address::new_from_array([0; 32]))
}
pub struct ReleaseInputs {
    pub position: rivalt_v03_core::Position,
    pub risk: rivalt_v03_core::risk::Snapshot,
    pub fraction: u64,
    pub base_limit: u64,
    pub reserved_base: u64,
    pub reserved_cash: u64,
}
pub struct Sheet {
    pub release: Option<ReleaseInputs>,
    pub funded: i128,
    pub claims: i128,
    pub clean: bool,
    pub flat_credit: bool,
    pub safe_open_exit: bool,
    pub owner_residual: u128,
    pub root_cash: u64,
    pub lane_cash: u64,
    pub irredeemable: bool,
    pub q: i64,
    pub mark: i128,
    pub lane_active: u8,
}
pub fn read(s: &State, owner: &Address, accounts: &[AccountView]) -> Result<Sheet> {
    use marketriskentry as r;
    let [root, pos, lane, tail, risk, market_state] = accounts else {
        return Err(BAD);
    };
    for (i, a) in accounts.iter().enumerate() {
        if a.address().as_ref() != s.sheet[i] {
            return Err(BAD);
        }
    }
    let rd = account_data(risk, r::DISC)?;
    let st = account_data(market_state, marketstate::DISC)?;
    let clock = Clock::get()?;
    let mark = i128::from_le_bytes(field(&rd, r::PRICE)?);
    let index = i128::from_le_bytes(field(&rd, r::FUNDING_INDEX)?);
    let revision = field::<8>(&rd, r::CONFIG_REVISION)?;
    if field::<32>(&rd, r::MARKET)? != s.market
        || field::<32>(&rd, r::DOMAIN)? != s.domain
        || field::<32>(&st, marketstate::MARKET)? != s.market
        || revision != field(&st, marketstate::REVISION)?
        || rd[r::PROFILE] != 2
        || rd[r::MARKET_ID..r::MARKET_ID + 4] != s.mid.to_le_bytes()
        || !matches!(
            clock
                .slot
                .checked_sub(u64::from_le_bytes(field(&rd, r::PUBLISH_SLOT)?)),
            Some(0..=32)
        )
        || !matches!(
            clock
                .unix_timestamp
                .checked_sub(i64::from_le_bytes(field(&rd, r::PUBLISH_TIME)?)),
            Some(0..=15)
        )
        || clock.unix_timestamp >= i64::from_le_bytes(field(&rd, r::NEXT_FUNDING_TIME)?)
        || mark <= 0
        || u128::from_le_bytes(field(&rd, r::CONFIDENCE)?) > mark as u128 / 100
    {
        return Err(BAD);
    }
    let held = rd[r::SETTLEMENT_STATUS] != 0 || st[marketstate::STATUS] != 2;
    let mut result = Sheet {
        release: None,
        funded: i128::from(s.idle) * UNIT,
        claims: 0,
        clean: !held,
        flat_credit: false,
        safe_open_exit: false,
        owner_residual: 0,
        root_cash: 0,
        lane_cash: 0,
        irredeemable: held,
        q: 0,
        mark,
        lane_active: 0,
    };
    if !empty(tail) {
        let d = account_data(tail, traderresidualbalance::DISC)?;
        if field::<32>(&d, traderresidualbalance::OWNER)? != owner.to_bytes()
            || field::<32>(&d, traderresidualbalance::DOMAIN)? != s.domain
        {
            return Err(BAD);
        }
        let units = u128::from_le_bytes(field(&d, traderresidualbalance::UNITS)?);
        result.owner_residual = units;
        result.funded = result
            .funded
            .checked_add(i128::try_from(units).map_err(|_| BAD)?)
            .ok_or(BAD)?;
    }
    if empty(root) {
        if !empty(pos) || !empty(lane) {
            return Err(BAD);
        }
        return Ok(result);
    }
    let m = account_data(root, margin::DISC)?;
    if field::<32>(&m, margin::OWNER)? != owner.to_bytes()
        || field::<32>(&m, margin::DOMAIN)? != s.domain
        || m[margin::MODE] != 0
        || m[margin::KIND] != 1
        || field::<4>(&m, margin::ID)? != s.registry.to_le_bytes()
        || field::<4>(&m, margin::SLOTS)? != [0; 4]
        || field::<8>(&m, margin::SLOTS + 4)? != [0; 8]
    {
        return Err(BAD);
    }
    result.root_cash = u64::from_le_bytes(field(&m, margin::CASH)?);
    result.funded += i128::from(result.root_cash) * UNIT;
    let children = u16::from_le_bytes(field(&m, margin::CHILDREN)?);
    let reserved = field::<8>(&m, margin::RESERVED)? != [0; 8];
    result.clean &= !reserved;
    result.irredeemable |= reserved;
    if empty(pos) && empty(lane) {
        if children != 0 {
            return Err(BAD);
        }
        return Ok(result);
    }
    let ip = account_data(pos, isolated::DISC)?;
    let cap = account_data(lane, makerlane::DISC)?;
    if field::<32>(&ip, isolated::MARGIN)? != root.address().to_bytes()
        || field::<32>(&cap, makerlane::POSITION)? != pos.address().to_bytes()
        || children != u16::from(ip[isolated::CLOSED] == 0)
        || ip[isolated::CORE..isolated::CORE + 4] != s.mid.to_le_bytes()
    {
        return Err(BAD);
    }
    result.lane_active = cap[makerlane::ACTIVE];
    let core = &ip[isolated::CORE..];
    let q = i64::from_le_bytes(field(core, slot::Q)?);
    let tr = i128::from_le_bytes(field(core, slot::TRADING)?);
    let fu = i128::from_le_bytes(field(core, slot::FUNDING)?);
    let basis = i128::from_le_bytes(field(core, slot::BASIS)?);
    let checkpoint = i128::from_le_bytes(field(core, slot::CHECKPOINT)?);
    let cash = u64::from_le_bytes(field(&ip, isolated::CASH)?);
    let fraction = u64::from_le_bytes(field(&ip, isolated::FUNDED_REMAINDER)?);
    result.funded = result
        .funded
        .checked_add(i128::from(cash) * UNIT + i128::from(fraction))
        .ok_or(BAD)?;
    result.claims = i128::from(q)
        .checked_mul(mark)
        .and_then(|v| v.checked_mul(1_000_000))
        .and_then(|v| v.checked_sub(basis))
        .and_then(|v| v.checked_add(tr))
        .and_then(|v| v.checked_add(fu))
        .and_then(|v| v.checked_add(checkpoint))
        .and_then(|v| v.checked_sub(i128::from(q).checked_mul(index)?))
        .ok_or(BAD)?;
    let obligations = field::<8>(core, slot::RESERVATIONS)? != [0; 8]
        || field::<4>(core, slot::OPEN_ORDERS)? != [0; 4]
        || field::<8>(&cap, makerlane::RESERVED_BASE)? != [0; 8];
    result.clean &= q == 0 && basis == 0 && checkpoint == 0 && tr == 0 && fu == 0 && !obligations;
    result.flat_credit = q == 0
        && basis == 0
        && checkpoint == 0
        && tr >= 0
        && fu >= 0
        && (tr > 0 || fu > 0)
        && !obligations
        && !reserved;
    result.lane_cash = cash;
    let notional = i128::from(q)
        .checked_mul(mark)
        .and_then(|v| v.checked_mul(1_000_000))
        .ok_or(BAD)?;
    let open_pnl = notional.checked_sub(basis).ok_or(BAD)?;
    let due = checkpoint
        .checked_sub(i128::from(q).checked_mul(index).ok_or(BAD)?)
        .ok_or(BAD)?;
    let normal_equity = (i128::from(cash) * UNIT + i128::from(fraction))
        .checked_add(result.claims)
        .ok_or(BAD)?;
    let maintenance = u16::from_le_bytes(field(&rd, r::MAINTENANCE_BPS)?);
    let healthy = normal_equity.checked_mul(10_000).ok_or(BAD)?
        > notional
            .abs()
            .checked_mul(i128::from(maintenance))
            .ok_or(BAD)?;
    result.safe_open_exit = q != 0
        && healthy
        && !held
        && !reserved
        && !obligations
        && tr <= 0
        && fu <= 0
        && open_pnl <= 0
        && due <= 0;
    result.release = Some(ReleaseInputs {
        position: rivalt_v03_core::Position {
            q: q.into(),
            basis,
            trading: tr,
            funding: fu,
            checkpoint,
        },
        risk: rivalt_v03_core::risk::Snapshot {
            price: mark.checked_mul(1_000_000).ok_or(BAD)?,
            index,
            maintenance_bps: maintenance.into(),
            initial_bps: u16::from_le_bytes(field(&rd, r::INITIAL_BPS)?).into(),
        },
        fraction,
        base_limit: u64::from_le_bytes(field(&cap, makerlane::BASE_LIMIT)?),
        reserved_base: u64::from_le_bytes(field(&cap, makerlane::RESERVED_BASE)?),
        reserved_cash: u64::from_le_bytes(field(core, slot::RESERVATIONS)?),
    });
    result.irredeemable |= obligations;
    result.q = q;
    Ok(result)
}

/// Check the same live capital release that clearing would plan before allowing a forced full unwind.
pub fn queue_payable(s: &State, b: &crate::Book, v: &Sheet, budget: &AccountView) -> Result<bool> {
    use rivalt_v03_core::withdrawal::{plan_maker_release, MakerLimits};
    if budget.address().to_bytes()
        != crate::derive(&CLEARING, &[b"exposure_cap", &s.mid.to_le_bytes(), &[0, 0]])
    {
        return Err(BAD);
    }
    let data = account_data(budget, exposurebudget::DISC)?;
    if field::<32>(&data, exposurebudget::MARKET)? != s.market {
        return Err(BAD);
    }
    if !v.safe_open_exit {
        return Ok(false);
    }
    let face = v.funded.checked_add(v.claims).ok_or(BAD)?;
    if face <= 0 || face % UNIT != 0 || b.supply()? == 0 {
        return Ok(false);
    }
    let need = (u128::try_from(face / UNIT).map_err(|_| BAD)? * u128::from(b.queued()?))
        .div_ceil(u128::from(b.supply()?))
        .saturating_sub(u128::from(s.idle) + u128::from(v.root_cash));
    if need == 0 {
        return Ok(true);
    }
    let values = v.release.as_ref().ok_or(BAD)?;
    let limits = MakerLimits {
        base_limit: values.base_limit,
        reserved_base: values.reserved_base,
        reserved_cash: values.reserved_cash,
        stress_bps: u16::from_le_bytes(field(&data, exposurebudget::MAKER_STRESS_BPS)?),
    };
    Ok(plan_maker_release(
        s.mid,
        values.position,
        values.risk,
        v.lane_cash,
        values.fraction,
        need.try_into().map_err(|_| BAD)?,
        limits,
    )
    .is_ok())
}
