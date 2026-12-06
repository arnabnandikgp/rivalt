use crate::{bounded, ceil_div, Error, Position, Result, BPS, MAX_CASH, SCALE};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ClaimsDelta {
    /// Signed economic claims, market settlement resources and external adjustment, in subatoms.
    pub claims: i128,
    pub resources: i128,
    pub adjustment: i128,
}

impl ClaimsDelta {
    pub(crate) fn checked(claims: i128, resources: i128, adjustment: i128) -> Result<Self> {
        if claims.checked_add(adjustment) != Some(resources) {
            return Err(Error::Arithmetic);
        }
        Ok(Self {
            claims,
            resources,
            adjustment,
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Transfer {
    pub position: Position,
    pub cash: i128,
    pub pool: i128,
    /// Signed whole atoms transferred from pool to account.
    pub paid: i128,
    pub journal: ClaimsDelta,
}

fn transfer(mut p: Position, cash: i128, pool: i128, paid: i128) -> Result<Transfer> {
    let previous_claim = p.trading + p.funding;
    let direction = paid.signum();
    let amount = paid.abs() * SCALE;
    let trading = (direction * p.trading).max(0).min(amount);
    p.trading -= direction * trading;
    p.funding -= direction * (amount - trading);
    Ok(Transfer {
        position: p.validate()?,
        cash: bounded(cash + paid, 0, MAX_CASH)?,
        pool: bounded(pool - paid, 0, MAX_CASH)?,
        paid,
        journal: ClaimsDelta::checked(p.trading + p.funding - previous_claim, -paid * SCALE, 0)?,
    })
}

/// Spend a committed lane's existing funded subatom remainder on its own prepared
/// debt. The ordinary whole-atom collection runs first. No extra atom or dust is minted.
pub fn collect_lane_fraction(
    position: Position,
    available_fraction: i128,
) -> Result<(Position, i128, ClaimsDelta)> {
    bounded(available_fraction, 0, SCALE - 1)?;
    let mut prepared = position.validate()?.net_realized();
    let prior = prepared.trading + prepared.funding;
    let paid = available_fraction.min((-prior).max(0));
    let trading = paid.min((-prepared.trading).max(0));
    prepared.trading += trading;
    prepared.funding += paid - trading;
    let delta = ClaimsDelta::checked(prepared.trading + prepared.funding - prior, paid, 0)?;
    Ok((prepared.validate()?, available_fraction - paid, delta))
}

pub fn collect(
    p: Position,
    price: i128,
    index: i128,
    cash: i128,
    reserved: i128,
    pool: i128,
) -> Result<Transfer> {
    bounded(cash, 0, MAX_CASH)?;
    bounded(reserved, 0, cash)?;
    bounded(pool, 0, MAX_CASH)?;
    let p = p.prepare(price, index)?;
    let owed = (-(p.trading + p.funding)).max(0) / SCALE;
    transfer(p, cash, pool, -owed.min(cash - reserved))
}

/// Single-market primitive. A cross adapter must first check every occupied
/// leg for current debts and supply the authoritative market gate.
pub fn fund(
    p: Position,
    price: i128,
    index: i128,
    cash: i128,
    pool: i128,
    requested: i128,
    minimum: i128,
    restricted: bool,
) -> Result<Transfer> {
    bounded(cash, 0, MAX_CASH)?;
    bounded(pool, 0, MAX_CASH)?;
    bounded(requested, 0, MAX_CASH)?;
    bounded(minimum, 0, requested)?;
    if restricted {
        return Err(Error::Restricted);
    }
    let p = p.prepare(price, index)?;
    let claim = p.trading + p.funding;
    if claim < 0 {
        return Err(Error::Debt);
    }
    let paid = (claim / SCALE).min(requested).min(pool);
    if paid < minimum {
        return Err(Error::Minimum);
    }
    transfer(p, cash, pool, paid)
}

/// Checks the authorized external funding movement and returns new balances
/// and its operation-derived X in subatoms. Source tokens cannot be reused.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Recovery {
    pub source: i128,
    pub vault: i128,
    pub pool: i128,
    pub journal: ClaimsDelta,
}

pub fn external_recovery(source: i128, vault: i128, pool: i128, atoms: i128) -> Result<Recovery> {
    bounded(source, 0, MAX_CASH)?;
    bounded(vault, 0, MAX_CASH)?;
    bounded(pool, 0, vault)?;
    bounded(atoms, 1, source)?;
    Ok(Recovery {
        source: source - atoms,
        vault: bounded(vault + atoms, 0, MAX_CASH)?,
        pool: pool + atoms,
        journal: ClaimsDelta::checked(0, atoms * SCALE, atoms * SCALE)?,
    })
}

/// Allocate the last atom only when the entire supplied portfolio is flat.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FinalFraction {
    pub position: Position,
    pub cash: i128,
    pub pool_credit_subatoms: i128,
    pub dust_credit_subatoms: i128,
    pub journal: ClaimsDelta,
}

pub fn collect_flat_fraction(
    occupied: &[Position],
    target: usize,
    cash: i128,
    reserved: i128,
) -> Result<FinalFraction> {
    bounded(cash, 1, MAX_CASH)?;
    bounded(reserved, 0, cash - 1)?;
    if occupied.len() > 16 || target >= occupied.len() {
        return Err(Error::IncompletePortfolio);
    }
    for leg in occupied {
        if leg.validate()?.q != 0 {
            return Err(Error::Bounds);
        }
    }
    // All legs are flat; the price and index contribute exactly zero. Net
    // opposite realized categories before extinguishing their remaining debt.
    let mut next = occupied[target].prepare(crate::PRICE_QUANTUM, 0)?;
    let debt = -(next.trading + next.funding);
    bounded(debt, 1, SCALE - 1)?;
    next.trading = 0;
    next.funding = 0;
    Ok(FinalFraction {
        position: next,
        cash: cash - 1,
        pool_credit_subatoms: debt,
        dust_credit_subatoms: SCALE - debt,
        journal: ClaimsDelta::checked(
            -(occupied[target].trading + occupied[target].funding),
            debt,
            0,
        )?,
    })
}

pub fn route_fee(total_notional: i128) -> Result<i128> {
    bounded(total_notional, 0, 2 * crate::MAX_LOTS * crate::MAX_PRICE)?;
    ceil_div(total_notional * 2, BPS * SCALE)
}

/// Whole-atom reallocation between two disjoint funded buckets on one shard.
pub fn move_funded(source: u64, destination: u64, amount: u64) -> Result<(u64, u64)> {
    let cap = MAX_CASH as u64;
    if source > cap || destination > cap || amount == 0 {
        return Err(Error::Bounds);
    }
    let debit = source.checked_sub(amount).ok_or(Error::Bounds)?;
    let credit = destination
        .checked_add(amount)
        .filter(|v| *v <= cap)
        .ok_or(Error::Bounds)?;
    Ok((debit, credit))
}

pub fn classify_fee(atoms: i128, previous_carry: u8) -> Result<(i128, i128, u8)> {
    bounded(atoms, 0, MAX_CASH)?;
    bounded(i128::from(previous_carry), 0, 3)?;
    let units = atoms + i128::from(previous_carry);
    let insurance = units / 4;
    Ok((insurance, atoms - insurance, (units % 4) as u8))
}

/// Return margin cash, shard allocation, and the required physical vault balance after SPL CPI.
pub fn external_cash(
    cash: u64,
    allocated: u64,
    vault: u64,
    amount: u64,
    withdraw: bool,
) -> Result<(u64, u64, u64)> {
    if cash > allocated || allocated > MAX_CASH as u64 || allocated > vault || amount == 0 {
        return Err(Error::Bounds);
    }
    let change = |initial: u64| {
        if withdraw {
            initial.checked_sub(amount)
        } else {
            initial.checked_add(amount)
        }
    };
    let cash = change(cash).ok_or(Error::Bounds)?;
    let allocated = change(allocated)
        .filter(|value| *value <= MAX_CASH as u64)
        .ok_or(Error::Bounds)?;
    let vault = change(vault).ok_or(Error::Bounds)?;
    Ok((cash, allocated, vault))
}

/// Complete permissionless collection plan. Each pool receives an incremental credit, with
/// the adapter checking its actual capacity and exact identity before committing the plan.
pub fn collect_portfolio(
    cash: i128,
    reserved: i128,
    rows: &[(u32, Position, crate::risk::Snapshot)],
) -> Result<(i128, Vec<crate::withdrawal::Collection>)> {
    collect_sorted(cash, reserved, rows, false)
}

/// Allocate exact debt in market-ID order. Custody moves in whole atoms once for
/// the complete portfolio; a later market may receive credit without another debit.
pub(crate) fn collect_sorted(
    cash: i128,
    reserved: i128,
    rows: &[(u32, Position, crate::risk::Snapshot)],
    withdrawal: bool,
) -> Result<(i128, Vec<crate::withdrawal::Collection>)> {
    crate::risk::portfolio(cash, reserved, rows)?;
    let round_up = withdrawal || rows.iter().all(|(_, p, _)| p.q == 0);
    let mut total = 0i128;
    let mut plan = Vec::with_capacity(rows.len());
    for &(market, position, snap) in rows {
        let position = if withdrawal {
            position.realize_funding(snap.index)?.net_realized()
        } else {
            position.prepare(snap.price, snap.index)?
        };
        let debt = (-(position.trading + position.funding)).max(0);
        total = total.checked_add(debt).ok_or(Error::Arithmetic)?;
        plan.push(crate::withdrawal::Collection {
            market,
            position,
            atoms: 0,
            pool_subatoms: debt,
            dust_subatoms: 0,
        });
    }
    let required = total / SCALE + i128::from(round_up && total % SCALE != 0);
    if withdrawal && required > cash - reserved {
        return Err(Error::Debt);
    }
    let debit = required.min(cash - reserved);
    let backing = debit * SCALE;
    let mut allocated = 0;
    for row in &mut plan {
        let credit = row.pool_subatoms.min(backing - allocated);
        row.pool_subatoms = credit;
        if credit == 0 {
            continue;
        }
        let p = &mut row.position;
        let trading = credit.min((-p.trading).max(0));
        p.trading += trading;
        p.funding += credit - trading;
        p.validate()?;
        let previous_atoms = ceil_div(allocated, SCALE)?;
        allocated += credit;
        row.atoms = ceil_div(allocated, SCALE)? - previous_atoms;
        if allocated == total {
            row.dust_subatoms = backing - allocated;
        }
    }
    Ok((cash - debit, plan))
}

fn collect_row(
    market: u32,
    position: Position,
    snapshot: crate::risk::Snapshot,
    cash: i128,
    reserved: i128,
    fraction: i128,
    all_flat: bool,
) -> Result<(crate::withdrawal::Collection, i128)> {
    let whole = collect(position, snapshot.price, snapshot.index, cash, reserved, 0)?;
    let mut p = whole.position;
    let mut atoms = -whole.paid;
    let mut credit = atoms * SCALE;
    let mut dust = 0;
    let mut remaining = fraction;
    if fraction != 0 {
        let (after, retained, journal) = collect_lane_fraction(p, fraction)?;
        p = after;
        remaining = retained;
        credit += journal.resources;
    }
    if all_flat && whole.cash > reserved && (1..SCALE).contains(&-(p.trading + p.funding)) {
        let final_atom = collect_flat_fraction(&[p], 0, whole.cash, reserved)?;
        p = final_atom.position;
        atoms += 1;
        credit += final_atom.pool_credit_subatoms;
        dust = final_atom.dust_credit_subatoms;
    }
    Ok((
        crate::withdrawal::Collection {
            market,
            position: p,
            atoms,
            pool_subatoms: credit,
            dust_subatoms: dust,
        },
        remaining,
    ))
}

/// Use only the isolated lane's own funded cash and remainder. The movement counts whole
/// custody atoms separately from the exact market pool and dust credits.
pub fn collect_isolated_lane(
    market: u32,
    position: Position,
    snapshot: crate::risk::Snapshot,
    cash: i128,
    reserved: i128,
    fraction: i128,
) -> Result<(crate::withdrawal::Collection, i128)> {
    crate::risk::funded_units(cash, fraction)?;
    snapshot.validate()?;
    collect_row(
        market,
        position,
        snapshot,
        cash,
        reserved,
        fraction,
        position.q == 0,
    )
}

#[cfg(all(kani, feature = "unified"))]
mod unified_proofs;
