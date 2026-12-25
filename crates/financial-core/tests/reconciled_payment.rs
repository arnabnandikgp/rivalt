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
