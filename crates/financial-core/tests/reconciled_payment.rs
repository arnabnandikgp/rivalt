use rivalt_v03_core::obligations::live::Record;
#[path = "../examples/support/payment_book.rs"]
mod payment_book;
use payment_book::*;
use rivalt_v03_core::{
    default::MarketPolicy,
    obligations::payment::{plan, Backing, Claim},
    SCALE,
};

#[test]
fn either_winner_can_go_first_without_enabling_trading() {
    for (first, last) in [(1, 2), (2, 1)] {
        let r = register();
        let checked = scan(r, &[claim(1).record, claim(2).record], first);
        let a = plan(
            SCOPE,
            backing(),
            &[r],
            &[checked.scan()],
            checked,
            snapshot(),
            claim(first),
        )
        .unwrap();
        assert_eq!(
            (a.transfer.cash, a.transfer.pool, a.transfer.paid),
            (150, 50, 50)
        );
        assert_eq!(a.backing.policy, backing().policy);
        assert_eq!(a.register.directory().members, 1);
        assert!(!a.member.live());
        assert!(plan(
            SCOPE,
            a.backing,
            &[a.register],
            &[checked.scan()],
            checked,
            snapshot(),
            claim(last)
        )
        .is_err());
        let current = scan(a.register, &[claim(last).record], last);
        let b = plan(
            SCOPE,
            a.backing,
            &[a.register],
            &[current.scan()],
            current,
            snapshot(),
            claim(last),
        )
        .unwrap();
        assert_eq!(
            (b.transfer.cash, b.transfer.pool, b.transfer.paid),
            (150, 0, 50)
        );
        assert_eq!(b.register.directory().members, 0);
        assert_eq!(b.backing.active_atoms, 302);
        assert_eq!(b.backing.settlement_atoms, 7);
        assert_eq!(b.backing.vault_atoms, 312);
        assert_eq!(b.backing.posted_fee_atoms, 3);
        assert_eq!(b.backing.policy, backing().policy);
        assert!(b.backing.isolated_default);
        for t in [a.transfer, b.transfer] {
            assert_eq!(t.journal.claims, -50 * SCALE);
            assert_eq!(t.journal.resources, -50 * SCALE);
            assert_eq!(t.journal.adjustment, 0);
        }
    }
}

#[test]
fn no_partial_coverage_or_other_earmarks_can_fund_a_claim() {
    let r = register();
    let checked = scan(r, &[claim(1).record, claim(2).record], 1);
    let b = backing();
    let c = claim(1);
    for changed in [
        Backing {
            pool_units: 80 * SCALE as u128,
            settlement_atoms: 87,
            ..b
        },
        Backing { dust_units: 1, ..b },
        Backing {
            cross_holds: 1,
            ..b
        },
        Backing {
            isolated_default: false,
            ..b
        },
        Backing {
            insurance_refund_units: 1,
            ..b
        },
        Backing {
            unfinished_cases: 1,
            ..b
        },
        Backing {
            other_settlement_units: b.other_settlement_units + 1,
            ..b
        },
        Backing {
            vault_atoms: 311,
            ..b
        },
        Backing {
            active_atoms: u64::MAX,
            ..b
        },
        Backing {
            policy: MarketPolicy {
                revision: 3,
                ..b.policy
            },
            ..b
        },
    ] {
        assert!(plan(
            SCOPE,
            changed,
            &[r],
            &[checked.scan()],
            checked,
            snapshot(),
            c
        )
        .is_err());
    }
    assert!(plan(SCOPE, b, &[r], &[], checked, snapshot(), c).is_err());
    for wrong in [
        claim(2),
        claim(3),
        Claim {
            record: Record {
                generation: 3,
                ..c.record
            },
            ..c
        },
    ] {
        assert!(plan(
            SCOPE,
            b,
            &[r],
            &[checked.scan()],
            checked,
            snapshot(),
            wrong
        )
        .is_err());
    }
    let partial = Claim {
        requested: 17,
        minimum: 17,
        ..c
    };
    let a = plan(
        SCOPE,
        b,
        &[r],
        &[checked.scan()],
        checked,
        snapshot(),
        partial,
    )
    .unwrap();
    assert_eq!(a.register.directory().members, 2);
    assert_eq!(a.backing.pool_units, 83 * SCALE as u128);
    let mut next = Claim {
        cash: 117,
        record: a.member,
        ..c
    };
    next.state.position = a.transfer.position;
    let updated = scan(a.register, &[a.member, claim(2).record], 1);
    assert!(plan(
        SCOPE,
        a.backing,
        &[a.register],
        &[updated.scan()],
        updated,
        snapshot(),
        next
    )
    .is_err());
    next.minimum = 33;
    let rest = plan(
        SCOPE,
        a.backing,
        &[a.register],
        &[updated.scan()],
        updated,
        snapshot(),
        next,
    )
    .unwrap();
    assert_eq!(rest.transfer.paid, 33);
    assert_eq!(rest.transfer.cash, 150);
    assert_eq!(rest.backing.pool_units, 50 * SCALE as u128);
}
#[test]
fn current_registers_match_full_observation_and_preserve_each_remaining_claim() {
    use rivalt_v03_core::obligations::{
        live::{observe, OrderedScan, Register},
        payment::plan_current,
        scan::{Scope, PAGE_LIMIT},
        Layout,
    };
    for count in [24_usize, 25, 1000, 10_000] {
        for shards in [1_u16, 8, 32] {
            let scope = Scope {
                layout: Layout { market: 1, shards },
                ..SCOPE
            };
            let mut registers: Vec<_> = (0..shards)
                .map(|i| Register::new(scope.layout, i, 1).unwrap())
                .collect();
            let mut members = vec![Vec::new(); usize::from(shards)];
            let mut canonical = Vec::new();
            let amount = count as u64 * 50;
            let mut b = Backing {
                pool_units: amount as u128 * SCALE as u128,
                settlement_atoms: amount + 7,
                active_atoms: count as u64 * 100 + 2,
                vault_atoms: count as u64 * 150 + 12,
                ..backing()
            };
            for i in 0..count {
                let mut c = claim(1);
                c.record.address[..8].copy_from_slice(&(i as u64).to_be_bytes());
                let index = i % usize::from(shards);
                c.record.shard = index as u16;
                let r = &mut registers[index];
                *r = r.replace(r.directory(), None, c.record).unwrap();
                members[index].push(c.record);
                canonical.push(c);
            }
            let compare = |regs: &[Register], rows: &[Vec<Record>]| {
                let scans: Vec<_> = regs
                    .iter()
                    .zip(rows)
                    .map(|(&r, members)| {
                        let mut scan = OrderedScan::start(scope, r).unwrap();
                        for page in members.chunks(PAGE_LIMIT) {
                            scan = scan.advance(scope, r, page).unwrap();
                        }
                        scan
                    })
                    .collect();
                assert_eq!(
                    observe(scope.layout, regs, None),
                    observe(scope.layout, regs, Some((scope, &scans)))
                );
            };
            compare(&registers, &members);
            assert!(plan_current(scope, b, &registers[1..], snapshot(), canonical[0]).is_err());
            // Each subsequent claim is the authentic slot under the same write lock.
            // The full directory is the independent comparator, never a payment input.
            for (i, c) in canonical.into_iter().enumerate().rev() {
                let idx = usize::from(c.record.shard);
                let p = plan_current(scope, b, &registers, snapshot(), c).unwrap();
                assert_eq!(members[idx].pop(), Some(c.record));
                assert_eq!(p.transfer.paid, 50);
                assert_eq!(p.backing.pool_units, i as u128 * 50 * SCALE as u128);
                assert_eq!(p.backing.policy, backing().policy);
                assert_eq!(p.backing.vault_atoms, b.vault_atoms);
                registers[idx] = p.register;
                b = p.backing;
                if i == count / 2 || i == 0 {
                    compare(&registers, &members);
                }
            }
            assert!(registers.iter().all(|r| r.directory().members == 0));
            assert_eq!(b.settlement_atoms, 7);
        }
    }
}
/// Keep total positive credit exactly covered while changing a different
/// register entry. Never infer permission from the beneficiary shard alone.
#[test]
fn current_payment_checks_other_shards_and_exact_partition() {
    use rivalt_v03_core::obligations::{
        live::Register, payment::plan_current, Contribution, Layout, SlotState,
    };
    use rivalt_v03_core::Position;

    let scope = rivalt_v03_core::obligations::scan::Scope {
        layout: Layout {
            market: 1,
            shards: 2,
        },
        ..SCOPE
    };
    let one = Register::new(scope.layout, 0, 1).unwrap();
    let two = Register::new(scope.layout, 1, 1).unwrap();
    let beneficiary = claim(1);
    let one = one
        .replace(one.directory(), None, beneficiary.record)
        .unwrap();
    let second = Record {
        shard: 1,
        ..claim(2).record
    };
    let two = two.replace(two.directory(), None, second).unwrap();
    let b = backing();
    let run =
        |rows: &[Register], backing| plan_current(scope, backing, rows, snapshot(), beneficiary);
    assert!(run(&[one, two], b).is_ok());
    for rows in [&[one][..], &[two, one], &[one, one]] {
        assert!(run(rows, b).is_err());
    }
    for atoms in [99, 101] {
        let altered = Backing {
            pool_units: atoms * SCALE as u128,
            settlement_atoms: atoms as u64 + 7,
            vault_atoms: 313,
            ..b
        };
        assert!(run(&[one, two], altered).is_err());
    }
    let slot = |s| Contribution::slot(s).unwrap();
    for blocker in [
        Contribution::RECEIPT,
        slot(SlotState {
            funded_fraction: 1,
            ..SlotState::default()
        }),
        slot(SlotState {
            reserved_atoms: 1,
            ..SlotState::default()
        }),
        slot(SlotState {
            orders: 1,
            ..SlotState::default()
        }),
        slot(SlotState {
            position: Position {
                trading: -SCALE,
                ..Position::default()
            },
            ..SlotState::default()
        }),
        slot(SlotState {
            position: Position::default().fill(1, SCALE, 0).unwrap(),
            ..SlotState::default()
        }),
    ] {
        let extra = Record {
            address: [3; 32],
            value: blocker,
            ..second
        };
        let blocked = two.replace(two.directory(), None, extra).unwrap();
        assert_eq!(two.totals().credit_units, blocked.totals().credit_units);
        assert!(run(&[one, blocked], b).is_err());
        let clear = Record {
            value: Contribution::EMPTY,
            ..extra
        };
        let restored = blocked
            .replace(blocked.directory(), Some(extra), clear)
            .unwrap();
        assert!(run(&[one, restored], b).is_ok());
    }
    let cross = Record {
        value: slot(SlotState {
            cross: true,
            ..claim(2).state
        }),
        ..second
    };
    let other = two.replace(two.directory(), Some(second), cross).unwrap();
    assert_eq!(two.totals().credit_units, other.totals().credit_units);
    assert!(run(&[one, other], b).is_err());
}
