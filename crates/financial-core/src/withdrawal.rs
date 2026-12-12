//! Plan an ordinary withdrawal against the complete sorted portfolio before moving custody.
use crate::{
    bounded,
    risk::{portfolio, Snapshot},
    Error, Position, Result, MAX_CASH,
};

#[derive(Debug)]
pub struct Collection {
    pub market: u32,
    pub position: Position,
    pub atoms: i128,
    pub pool_subatoms: i128,
    pub dust_subatoms: i128,
}

#[derive(Debug)]
pub struct Withdrawal {
    pub collections: Vec<Collection>,
    /// Funded balance after debt collection, before the external transfer.
    pub available_cash: i128,
}

pub fn plan(
    cash: i128,
    reserved: i128,
    amount: i128,
    rows: &[(u32, Position, Snapshot)],
) -> Result<Withdrawal> {
    bounded(cash, 0, MAX_CASH)?;
    bounded(reserved, 0, cash)?;
    bounded(amount, 1, cash - reserved)?;
    let (available, collections) = crate::settlement::collect_sorted(cash, reserved, rows, true)?;
    let post: Vec<_> = collections
        .iter()
        .zip(rows)
        .map(|(row, &(_, _, snap))| (row.market, row.position, snap))
        .collect();
    if amount > available - reserved
        || !portfolio(available - amount, reserved, &post)?.admits(0)?
    {
        return Err(Error::Minimum);
    }
    Ok(Withdrawal {
        collections,
        available_cash: available,
    })
}

/// Settle an isolated maker's due realized debt before releasing whole atoms.
/// Keep its open basis intact. Whole debt uses whole cash, then the lane's own
/// funded remainder covers fractional debt before charging a final whole atom.
fn maker_collection(
    market: u32,
    position: Position,
    snapshot: Snapshot,
    cash: u64,
    reserved: u64,
    fraction: u64,
) -> Result<(Collection, u64)> {
    use crate::risk::funded_units;
    funded_units(cash.into(), fraction.into())?;
    snapshot.validate()?;
    let prepared = position
        .validate()?
        .realize_funding(snapshot.index)?
        .net_realized();
    let tail = (-(prepared.trading + prepared.funding)).max(0) % crate::SCALE;
    let applied = tail.min(i128::from(fraction));
    let (prepared, _, journal) = crate::settlement::collect_lane_fraction(prepared, applied)?;
    let (_, rows) = crate::settlement::collect_sorted(
        cash.into(),
        reserved.into(),
        &[(market, prepared, snapshot)],
        true,
    )?;
    let mut row = rows.into_iter().next().ok_or(Error::IncompletePortfolio)?;
    row.pool_subatoms += journal.resources;
    Ok((row, fraction - applied as u64))
}

/// Apply normal funded initial margin and the separately rounded ordinary maker stress.
fn maker_admission(
    market: u32,
    position: Position,
    snapshot: Snapshot,
    cash: u64,
    fraction: u64,
    reserved: u64,
    stress_bps: u16,
) -> Result<()> {
    let position = position.validate()?;
    let units = crate::risk::funded_units(cash.into(), fraction.into())?;
    let health =
        crate::risk::portfolio_funded(units, reserved.into(), &[(market, position, snapshot)])?;
    let rate = bounded(i128::from(stress_bps), 0, crate::BPS)?;
    let stress = crate::ceil_div(
        position.q.abs() * snapshot.price * rate,
        crate::BPS * crate::SCALE,
    )?;
    if !health.admits(stress)? {
        return Err(Error::Minimum);
    }
    Ok(())
}

/// Authenticated active-lane limits. The assigned lot ceiling remains exclusive
/// across this transfer. Future fills must independently pass funded admission.
pub struct MakerLimits {
    pub base_limit: u64,
    pub reserved_base: u64,
    pub reserved_cash: u64,
    pub stress_bps: u16,
}

pub struct MakerRelease {
    pub collection: Collection,
    pub cash: u64,
    pub fraction: u64,
}

pub fn plan_maker_release(
    market: u32,
    position: Position,
    snapshot: Snapshot,
    cash: u64,
    fraction: u64,
    amount: u64,
    limits: MakerLimits,
) -> Result<MakerRelease> {
    let headroom = limits
        .base_limit
        .checked_sub(limits.reserved_base)
        .ok_or(Error::Bounds)?;
    if amount == 0 || position.q.unsigned_abs() > u128::from(headroom) {
        return Err(Error::Bounds);
    }
    let (collection, fraction) = maker_collection(
        market,
        position,
        snapshot,
        cash,
        limits.reserved_cash,
        fraction,
    )?;
    let collected = u64::try_from(collection.atoms).map_err(|_| Error::Arithmetic)?;
    let cash = cash
        .checked_sub(collected)
        .and_then(|n| n.checked_sub(amount))
        .ok_or(Error::Debt)?;
    maker_admission(
        market,
        collection.position,
        snapshot,
        cash,
        fraction,
        limits.reserved_cash,
        limits.stress_bps,
    )?;
    Ok(MakerRelease {
        collection,
        cash,
        fraction,
    })
}

#[cfg(kani)]
#[kani::proof]
#[kani::unwind(8)]
fn exact_maker_release_preserves_reserved_cash_and_admission() {
    // One lot, no claims. Independently check every 8-bit starting balance,
    // request and reserve, in either direction, against the 12-atom funded floor.
    let cash = u64::from(kani::any::<u8>());
    let amount = u64::from(kani::any::<u8>());
    let reserved = u64::from(kani::any::<u8>());
    let short: bool = kani::any();
    let q = if short { -1 } else { 1 };
    let position = Position {
        q,
        basis: q * 100 * crate::SCALE,
        ..Position::default()
    };
    let snapshot = Snapshot {
        price: 100 * crate::SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let plan = plan_maker_release(
        0,
        position,
        snapshot,
        cash,
        0,
        amount,
        MakerLimits {
            base_limit: 5,
            reserved_base: 1,
            reserved_cash: reserved,
            stress_bps: 200,
        },
    );
    assert_eq!(plan.is_ok(), amount > 0 && cash >= amount + 12 + reserved);
    if let Ok(after) = plan {
        assert_eq!(after.cash + amount, cash);
        assert_eq!(after.collection.position, position);
        assert_eq!(after.collection.pool_subatoms, 0);
        assert_eq!(after.collection.dust_subatoms, 0);
        kani::cover!(
            after.cash == 12 + reserved && short && reserved > 0,
            "short release at the reserved boundary"
        );
        kani::cover!(
            cash == 100 && amount == 88 && !short,
            "88-atom owner release"
        );
    } else {
        kani::cover!(
            amount + reserved + 11 == cash && amount > 0,
            "first atom below admission"
        );
    }
}
