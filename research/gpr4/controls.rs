//! Exercise the actual release libraries, independently of both bank overlays.
use rivalt_v03_core::{
    adl,
    cohort::FundedCohort,
    receipt::Receipt,
    risk::{portfolio, Snapshot},
    settlement::ClaimsDelta,
    takeover::{value, Receiver},
    Position, SCALE as U,
};
use rivalt_vault_common::epoch::{settle, Book};
fn snapshot(p: i128, f: i128) -> Snapshot {
    Snapshot {
        price: p * U,
        index: f * U,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
fn open(q: i128, p: i128) -> Position {
    Position::default().fill(q, p * U, 0).unwrap()
}

#[test]
fn real_closure_precedes_impairment() {
    let snap = snapshot(98, 0);
    let long = open(3, 100);
    let flat = Receiver {
        position: Position::default(),
        committed_cash: 80,
        reserved_cash: 0,
        max_base: 3,
        reserved_base: 0,
        stress_atoms: 1,
    };
    let no_room = Receiver {
        reserved_base: 1,
        ..flat
    };
    let no_cash = Receiver {
        committed_cash: 0,
        ..flat
    };
    for r in [no_room, no_cash] {
        assert!(value(14, snap, long, 1, 0, r).is_err());
    }
    assert!(value(14, snap, long, 1, 1, flat).is_err());
    let transfer = value(14, snap, long, 1, 0, flat).unwrap();
    assert_eq!(
        (
            transfer.transferred,
            transfer.receiver_after.q,
            transfer.equity
        ),
        (3, 3, -5 * U)
    );
    let mut stale = open(-3, 98);
    stale.trading = 20 * U;
    assert!(adl::full_pair(snap, long, U, stale, 0).is_err());
    assert!(adl::full_pair(snap, long, U, open(-1, 120), 0).is_err());
    let pair = adl::full_pair(snap, long, U, open(-3, 100), 0).unwrap();
    assert_eq!(
        (pair.aggregate_notional, pair.sacrificed_profit),
        (299 * U, 5 * U)
    );
    assert_eq!(pair.opposite_after.q, 0);
    assert_eq!(pair.opposite_after.trading, U);
    assert_eq!(pair.pool_after, U);
    assert_eq!(pair.journal.adjustment, 0);
}

#[test]
fn refund_is_not_capacity_or_a_later_reserve() {
    // K=97 and 99 at Y=98. Four atoms held for a possible loss, one spent.
    let cell = FundedCohort {
        members: 2,
        generation: 7,
        q: 2,
        w: 196 * U,
        cash: (20 * U) as u128,
    };
    let (receipt, j) = Receipt::commit(cell, 96 * U, 100 * U, snapshot(98, 0), 0, 4).unwrap();
    assert_eq!(
        j,
        ClaimsDelta {
            claims: 20 * U,
            resources: 24 * U,
            adjustment: 4 * U
        }
    );
    let r = receipt.reserves();
    assert_eq!(
        (r.claim_units, r.refund_units, r.available_units),
        (4 * U, 4 * U, 16 * U)
    );
    assert!(receipt.finalize(0).is_err());
    for incomes in [[U, -U], [-U, U]] {
        let mut book = receipt;
        let (mut t, mut s, mut x) = (20 * U, 24 * U, 4 * U);
        for equity in incomes {
            let (next, event) = book.materialize(equity).unwrap();
            t += event.claims;
            s -= equity.max(0);
            x += equity.min(0);
            assert_eq!(t - s + x, 0);
            book = next;
        }
        let end = book.finalize(0).unwrap();
        assert_eq!(end.refund_atoms, 3);
        assert_eq!(end.release_units, 4 * U);
        assert_eq!(end.source_units, 0);
        assert_eq!(t - s + end.refund_atoms * U + x + end.journal.adjustment, 0);
        assert_eq!(r.available_units + end.release_units, 20 * U);
        assert_eq!(4 - r.draw_atoms, 0); // gross epoch allowance
        assert!(book.materialize(0).is_err());
    }
}

#[test]
fn managed_vault_uses_one_checkpoint_and_excludes_old_reserves() {
    // Two equal LPs. A continuing short has a 20-unit protected claim.
    // NAV includes it, the available margin and redemption buffer do not.
    let mut p = open(-1, 88);
    p.trading = 20 * U;
    let h = portfolio(40, 0, &[(14, p, snapshot(88, 0))]).unwrap();
    assert_eq!((h.equity, h.eligible), (60 * U, 40 * U));
    let mut b = Book::default();
    for member in &mut b.0[..2] {
        member.shares = 50;
    }
    b.request(0, 50, 5, 5000, 100).unwrap();
    assert!(b.eligible(5).unwrap());
    // Idle 60, committed 40. Pure epoch math would accept a 60-atom
    // redemption, which is why the external clean-valuation gate matters.
    assert_eq!(settle(&b, 120, 60, false).unwrap().reserve, 60);
    assert_ne!(p.q, 0);
    let closed = p.fill(1, 88 * U, 0).unwrap();
    assert_eq!(closed.trading, 20 * U);
    let transfer =
        rivalt_v03_core::settlement::fund(closed, 88 * U, 0, 40, 20, 20, 20, false).unwrap();
    assert_eq!(transfer.paid, 20);
    let after = settle(&b, 120, 120, false).unwrap();
    assert_eq!(after.reserve, 60);
    assert_eq!(after.book.supply().unwrap(), 50);
    assert_eq!(after.rights[0], 60 * after.denominator);
    assert!(settle(&b, 120, 59, false).is_err());
}

#[test]
fn proportional_unlock_tracks_only_the_original_generation() {
    let mut p = open(2, 100);
    let mut locked = 10 * U;
    for (change, expected) in [
        (2, 10 * U),
        (-1, 15 * U / 2),
        (1, 15 * U / 2),
        (-1, 45 * U / 8),
        (-4, 0),
    ] {
        let q = p.q;
        p = p.fill(change, 100 * U, 0).unwrap();
        if q.signum() != p.q.signum() {
            locked = 0
        } else if p.q.abs() < q.abs() {
            locked = locked * p.q.abs() / q.abs();
        }
        assert_eq!(locked, expected);
    }
    assert_eq!(p.q, -1);
    assert_eq!(p.trading, 0);
}
