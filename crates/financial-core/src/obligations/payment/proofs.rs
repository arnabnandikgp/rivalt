//! FV07A. The actual planner starts from two fresh registers and canonical slots.
//! Authority, account decoding and application of the returned plan are external.
use super::*;
use crate::obligations::Layout;
use crate::Position;

const SCOPE: Scope = Scope {
    layout: Layout {
        market: 1,
        shards: 2,
    },
    epoch: 1,
    policy: 2,
};

fn book(pool: u64) -> Backing {
    Backing {
        policy: MarketPolicy {
            market: 1,
            status: SettlementStatus::Pending,
            epoch: 1,
            revision: 2,
        },
        isolated_default: true,
        cross_holds: 0,
        pool_units: u128::from(pool) * SCALE as u128,
        dust_units: 0,
        insurance_refund_units: 0,
        unfinished_cases: 0,
        vault_atoms: pool + 16,
        active_atoms: 7,
        posted_fee_atoms: 2,
        settlement_atoms: pool + 7,
        other_settlement_units: 7 * SCALE as u128,
    }
}

fn member(shard: u16, owed: u64) -> (Claim, Register) {
    let state = SlotState {
        position: Position {
            trading: (i128::from(owed) + 1) * SCALE,
            funding: -SCALE,
            ..Position::default()
        },
        ..SlotState::default()
    };
    let record = Record {
        address: [shard as u8 + 1; 32],
        market: 1,
        generation: 3,
        shard,
        value: Contribution::slot(state).unwrap(),
    };
    let claim = Claim {
        record,
        state,
        cash: 3,
        requested: 1,
        minimum: 1,
    };
    let r = Register::new(SCOPE.layout, shard, 1).unwrap();
    (claim, r.replace(r.directory(), None, record).unwrap())
}

fn mark() -> Snapshot {
    Snapshot {
        price: SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    }
}

#[kani::proof]
#[kani::unwind(34)]
fn fv07a_current_payment() {
    let first = u64::from(kani::any::<u8>() % 8) + 1;
    let second = u64::from(kani::any::<u8>()) + 1;
    let (mut claim, r) = member(0, first);
    let (_, other) = member(1, second);
    claim.requested = kani::any();
    claim.minimum = kani::any();
    let backing = book(first + second);
    let result = plan_current(SCOPE, backing, &[r, other], mark(), claim);
    let debit = first.min(claim.requested);
    let valid = debit > 0 && claim.requested <= MAX_CASH as u64 && claim.minimum <= debit;
    if valid {
        let out = result.unwrap();
        let left = first - debit;
        let mut expected = backing;
        expected.active_atoms += debit;
        expected.settlement_atoms -= debit;
        expected.pool_units -= u128::from(debit) * SCALE as u128;
        assert!(out.backing == expected);
        assert_eq!(out.transfer.cash, i128::from(claim.cash + debit));
        assert_eq!(out.transfer.pool, i128::from(left + second));
        assert_eq!(out.transfer.paid, i128::from(debit));
        assert_eq!(out.transfer.position.trading, i128::from(left) * SCALE);
        assert_eq!(out.transfer.position.funding, 0);
        assert_eq!(out.transfer.journal.claims, -i128::from(debit) * SCALE);
        assert_eq!(out.transfer.journal.resources, out.transfer.journal.claims);
        assert_eq!(out.transfer.journal.adjustment, 0);
        assert!(
            out.member
                == Record {
                    value: Contribution::slot(SlotState {
                        position: out.transfer.position,
                        ..claim.state
                    })
                    .unwrap(),
                    ..claim.record
                }
        );
        assert_eq!(out.register.directory().revision, 3);
        assert_eq!(out.register.directory().members, u64::from(left > 0));
        assert_eq!(
            out.register.totals().flat_credit(),
            Some(u128::from(left) * SCALE as u128)
        );
        assert_eq!(
            live::observe(SCOPE.layout, &[out.register, other], None)
                .unwrap()
                .flat_credit(),
            Some(expected.pool_units)
        );
    } else {
        assert!(result.is_err());
    }
    kani::cover!(valid && debit < first);
    kani::cover!(valid && debit == first);
    kani::cover!(!valid && claim.minimum > debit);
}

#[kani::proof]
#[kani::unwind(34)]
fn fv07a_independent_holds() {
    let (claim, first) = member(0, 5);
    let (_, second) = member(1, 8);
    let mut backing = book(13);
    let flags: u16 = kani::any();
    let set = |i: u32| flags & (1 << i) != 0;
    backing.isolated_default = !set(0);
    backing.cross_holds = set(1).into();
    backing.dust_units = set(2).into();
    backing.insurance_refund_units = set(3).into();
    backing.unfinished_cases = set(4).into();
    backing.vault_atoms -= u64::from(set(5));
    backing.other_settlement_units += u128::from(set(6));
    backing.policy.epoch += u64::from(set(7));
    backing.policy.revision += u64::from(set(8));
    if set(9) {
        backing.policy.status = SettlementStatus::Normal;
    }
    let mut rows = [first, second];
    if set(10) {
        rows[1] = second
            .replace(
                second.directory(),
                None,
                Record {
                    address: [3; 32],
                    market: 1,
                    shard: 1,
                    generation: 1,
                    value: Contribution::RECEIPT,
                },
            )
            .unwrap();
    }
    let out = plan_current(SCOPE, backing, &rows, mark(), claim);
    assert_eq!(out.is_ok(), flags & 2047 == 0);
    kani::cover!(out.is_ok());
    kani::cover!(flags == 1024 && out.is_err());
}
// Use a widened atom sum and an explicit carry bit for the partition.
// One fixed pool atom, arbitrary u128 earmarks and all four u64 balances.
#[kani::proof]
fn fv07a_backing_widths() {
    let mut b = book(1);
    b.active_atoms = kani::any();
    b.posted_fee_atoms = kani::any();
    b.settlement_atoms = kani::any();
    b.vault_atoms = kani::any();
    b.other_settlement_units = kani::any();
    let total = u128::from(b.active_atoms)
        + u128::from(b.posted_fee_atoms)
        + u128::from(b.settlement_atoms);
    let partition = u128::from(b.settlement_atoms) * SCALE as u128;
    let (units, carry) = b.pool_units.overflowing_add(b.other_settlement_units);
    let valid = total <= MAX_CASH as u128
        && total <= u128::from(b.vault_atoms)
        && !carry
        && units == partition;
    let result = b.reconcile(SCOPE, Some(b.pool_units));
    assert_eq!(result.is_ok(), valid);
    kani::cover!(valid && b.other_settlement_units == SCALE as u128);
    kani::cover!(valid && total == MAX_CASH as u128);
    kani::cover!(total > u128::from(u64::MAX) && result.is_err());
    kani::cover!(b.other_settlement_units == u128::MAX && result.is_err());
}
