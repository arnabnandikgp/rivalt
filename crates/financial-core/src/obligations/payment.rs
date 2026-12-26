//! Settlement-only calculation for an already verified isolated incident.
//! The adapter is responsible for canonical membership,
//! fresh inputs, beneficiary and signer, disjoint journals and complete writes.
use super::{
    live::{self, OrderedScan, Record, Register},
    scan::Scope,
    Contribution, SlotState,
};
use crate::{
    default::{MarketPolicy, SettlementStatus},
    risk::Snapshot,
    settlement::{fund, Transfer},
    Error, Result, MAX_CASH, SCALE,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Backing {
    pub policy: MarketPolicy,
    pub isolated_default: bool,
    pub cross_holds: u32,
    pub pool_units: u128,
    pub dust_units: u128,
    pub insurance_refund_units: u128,
    pub unfinished_cases: u64,
    pub vault_atoms: u64,
    /// Includes pending trading fees in the unified cash ledger.
    pub active_atoms: u64,
    pub posted_fee_atoms: u64,
    pub settlement_atoms: u64,
    /// Other earmarked settlement resources, in internal units.
    pub other_settlement_units: u128,
}

impl Backing {
    fn reconcile(&self, scope: Scope, credit: Option<u128>) -> Result<()> {
        let policy = self.policy.validate()?;
        if policy.status != SettlementStatus::Pending
            || (policy.market, policy.epoch, policy.revision)
                != (scope.layout.market, scope.epoch, scope.policy)
            || !self.isolated_default
            || self.cross_holds != 0
            || self.dust_units != 0
            || self.insurance_refund_units != 0
            || self.unfinished_cases != 0
            || credit != Some(self.pool_units)
            || self.pool_units % SCALE as u128 != 0
        {
            return Err(Error::Restricted);
        }
        let allocated = self
            .active_atoms
            .checked_add(self.posted_fee_atoms)
            .and_then(|v| v.checked_add(self.settlement_atoms))
            .ok_or(Error::Arithmetic)?;
        let reserved = self
            .pool_units
            .checked_add(self.other_settlement_units)
            .ok_or(Error::Arithmetic)?;
        if allocated > self.vault_atoms
            || i128::from(allocated) > MAX_CASH
            || reserved != u128::from(self.settlement_atoms) * SCALE as u128
        {
            return Err(Error::Restricted);
        }
        Ok(())
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Claim {
    pub record: Record,
    pub state: SlotState,
    pub cash: u64,
    pub requested: u64,
    pub minimum: u64,
}

/// Keep the beneficiary from the same ordered pass. This is a host
/// comparison path, not a requirement to rescan every market per payment.
#[derive(Clone, Copy, Debug)]
pub struct BeneficiaryScan {
    address: [u8; 32],
    member: Option<Record>,
    scan: OrderedScan,
}

impl BeneficiaryScan {
    pub fn start(scope: Scope, register: Register, address: [u8; 32]) -> Result<Self> {
        Ok(Self {
            address,
            member: None,
            scan: OrderedScan::start(scope, register)?,
        })
    }

    pub fn advance(mut self, scope: Scope, register: Register, rows: &[Record]) -> Result<Self> {
        self.scan = self.scan.advance(scope, register, rows)?;
        if let Some(record) = rows.iter().find(|r| r.address == self.address) {
            self.member = Some(*record);
        }
        Ok(self)
    }

    pub fn scan(&self) -> OrderedScan {
        self.scan
    }
}

pub struct Payment {
    pub transfer: Transfer,
    pub backing: Backing,
    pub member: Record,
    pub register: Register,
}

/// Check the full market before every plan. No cached unlock, no insurance
/// minimum, and no transition to normal trading. Any failed check returns
/// without mutating the inputs. A successful payment invalidates that scan.
pub fn plan(
    scope: Scope,
    backing: Backing,
    registers: &[Register],
    scans: &[OrderedScan],
    beneficiary: BeneficiaryScan,
    snapshot: Snapshot,
    claim: Claim,
) -> Result<Payment> {
    let total = live::observe(scope.layout, registers, Some((scope, scans)))?;
    if beneficiary.member != Some(claim.record)
        || scans.get(usize::from(claim.record.shard)) != Some(&beneficiary.scan)
    {
        return Err(Error::Restricted);
    }
    checked_payment(scope, backing, registers, total, snapshot, claim)
}

/// Bounded adapter for a fresh market with atomic membership from inception.
/// The adapter must read the entire canonical shard set and the actual current
/// beneficiary account under the same transaction locks. An arbitrary record,
/// user-supplied aggregate or a previously observed snapshot is insufficient.
pub fn plan_current(
    scope: Scope,
    backing: Backing,
    registers: &[Register],
    snapshot: Snapshot,
    claim: Claim,
) -> Result<Payment> {
    let total = live::observe(scope.layout, registers, None)?;
    checked_payment(scope, backing, registers, total, snapshot, claim)
}

fn checked_payment(
    scope: Scope,
    mut backing: Backing,
    registers: &[Register],
    total: super::Totals,
    snapshot: Snapshot,
    claim: Claim,
) -> Result<Payment> {
    snapshot.validate()?;
    backing.reconcile(scope, total.flat_credit())?;
    let old = claim.record;
    let before = claim.state;
    if old.market != scope.layout.market
        || before.cross
        || before.position.q != 0
        || before.funded_fraction != 0
        || before.orders != 0
        || before.reserved_atoms != 0
        || old.value != Contribution::slot(before)?
        || !old.live()
        || old.value.0.flat_credit().is_none()
        || claim.cash > backing.active_atoms
    {
        return Err(Error::Restricted);
    }
    let register = registers
        .get(usize::from(old.shard))
        .ok_or(Error::IncompletePortfolio)?;
    // The ordinary market remains restricted. Only this fully checked
    // transfer uses the same eligible categories and rounding as normal.
    let transfer = fund(
        before.position,
        snapshot.price,
        snapshot.index,
        i128::from(claim.cash),
        (backing.pool_units / SCALE as u128)
            .try_into()
            .map_err(|_| Error::Bounds)?,
        i128::from(claim.requested),
        i128::from(claim.minimum),
        false,
    )?;
    if transfer.paid <= 0 {
        return Err(Error::Minimum);
    }
    let member = Record {
        value: Contribution::slot(SlotState {
            position: transfer.position,
            ..before
        })?,
        ..old
    };
    let next = register.replace(register.directory(), Some(old), member)?;
    let paid = u64::try_from(transfer.paid).map_err(|_| Error::Bounds)?;
    backing.active_atoms = backing
        .active_atoms
        .checked_add(paid)
        .ok_or(Error::Arithmetic)?;
    backing.settlement_atoms = backing
        .settlement_atoms
        .checked_sub(paid)
        .ok_or(Error::Arithmetic)?;
    backing.pool_units = u128::try_from(transfer.pool).map_err(|_| Error::Bounds)? * SCALE as u128;
    let after = total.replace(old.value.0, member.value.0)?;
    backing.reconcile(scope, after.flat_credit())?;
    Ok(Payment {
        transfer,
        backing,
        member,
        register: next,
    })
}

#[cfg(kani)]
mod proofs;

#[cfg(kani)]
#[kani::proof]
fn recovery_payment_preserves_the_second_creditor() {
    // The approved example, with any valid positive whole-atom request.
    let (first, second) = (50i128, 50i128);
    let request = i128::from(kani::any::<u64>());
    kani::assume(request > 0 && request <= MAX_CASH);
    let p = crate::Position {
        trading: first * SCALE,
        ..crate::Position::default()
    };
    let result = fund(p, SCALE, 0, 0, first + second, request, 1, false).unwrap();
    assert_eq!(result.cash, request.min(first));
    assert_eq!(
        result.pool * SCALE,
        result.position.trading + second * SCALE
    );
    assert_eq!(result.journal.claims, result.journal.resources);
    assert_eq!(result.journal.adjustment, 0);
    kani::cover!(request < first);
    kani::cover!(request >= first);
}
