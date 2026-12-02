use super::*;
use crate::risk::{Contribution, Snapshot};
use crate::settlement::{collect, fund, route_fee};

fn snapshot(price: i128) -> Snapshot {
    Snapshot {
        price,
        index: 0,
        maintenance_bps: 5000,
        initial_bps: 5000,
    }
}

#[kani::proof]
#[kani::unwind(6)]
fn k05_funded_allocation() {
    let source = u64::from(kani::any::<u16>());
    let destination = u64::from(kani::any::<u16>());
    let amount = u64::from(kani::any::<u16>());
    let result = crate::settlement::move_funded(source, destination, amount);
    if amount > 0 && amount <= source {
        let (left, right) = result.unwrap();
        assert_eq!(source + destination, left + right);
        assert_eq!(right - destination, amount);
        assert_eq!(source - left, amount);
    } else {
        assert!(result.is_err());
    }
    assert!(crate::settlement::move_funded(1, MAX_CASH as u64, 1).is_err());
}

#[kani::proof]
#[kani::unwind(6)]
fn k17_nonzero_journal_and_flat_dust() {
    use crate::settlement::{collect_flat_fraction, external_recovery};
    let n = i128::from(kani::any::<u8>()) + 1;
    let injection = external_recovery(n, 5, 2, n).unwrap();
    assert_eq!(injection.vault + injection.source, n + 5);
    assert_eq!(injection.journal.adjustment, (injection.pool - 2) * SCALE);
    let leg = Position {
        trading: -n,
        ..Position::default()
    };
    let plan = collect_flat_fraction(&[leg], 0, 1, 0).unwrap();
    assert_eq!(
        plan.position.trading - leg.trading,
        plan.pool_credit_subatoms
    );
    assert_eq!(plan.dust_credit_subatoms + plan.pool_credit_subatoms, SCALE);
    assert_eq!(plan.cash, 0);
    assert!(collect_flat_fraction(&[plan.position], 0, 2, 0).is_err());
}

#[kani::proof]
#[kani::unwind(6)]
fn k14_two_legs_with_flat_claim() {
    use crate::risk::{portfolio, virtual_surplus};
    let cash = kani::any::<u8>() & 3;
    let flat_debt = kani::any::<u8>() & 15;
    let split = i8::from(kani::any::<bool>()) * 17 - 8;
    let mark = kani::any::<u8>() & 15;
    let m = snapshot(i128::from(mark) + 1);
    let a = Position {
        q: 2,
        basis: 40,
        trading: 5,
        ..Position::default()
    };
    let b = Position {
        q: -1,
        basis: -30,
        ..Position::default()
    };
    let f = Position {
        funding: -i128::from(flat_debt),
        ..Position::default()
    };
    let intercept = (i128::from(cash) * SCALE + a.trading + f.funding) * BPS;
    let h1 = virtual_surplus(a, m, i128::from(split)).unwrap();
    let h2 = virtual_surplus(b, m, intercept - i128::from(split)).unwrap();
    let h = portfolio(i128::from(cash), 0, &[(0, a, m), (1, b, m), (2, f, m)]).unwrap();
    assert_eq!(h1 + h2, h.surplus_bps);
    assert!(h.surplus_bps > 0 || h1 <= 0 || h2 <= 0);
}

#[kani::proof]
#[kani::unwind(6)]
fn k01_key_and_signed_floor() {
    let short: bool = kani::any();
    let cash: u8 = kani::any();
    let q = if short { -1 } else { 1 };
    let p = Position {
        q,
        basis: 3 * q * SCALE,
        ..Position::default()
    };
    let c = Contribution::isolated(p, cash.into()).unwrap();
    let m = snapshot(2 * SCALE);
    let e = i128::from(cash) * SCALE + q * m.price - p.basis;
    assert_eq!(c.surplus_bps(m).unwrap(), e * BPS - m.price * 5000);
    let (tick, page, slot) = c.tick(2 * SCALE).unwrap();
    let key = c.w * q;
    assert!(tick * 2 * SCALE <= key && key < (tick + 1) * 2 * SCALE);
    assert_eq!(tick, page * 64 + i128::from(slot));
    assert_eq!(Contribution::default().tick(1), Err(Error::Flat));
}

#[kani::proof]
#[kani::unwind(6)]
fn k02_fee_ceiling_and_bounds() {
    let multiple: u8 = kani::any();
    let tail: u8 = kani::any();
    let gross = i128::from(multiple) * 5000 * SCALE + i128::from(tail);
    assert_eq!(
        route_fee(gross).unwrap(),
        i128::from(multiple) + i128::from(tail != 0)
    );
    assert!(route_fee(i128::MAX).is_err());
    assert!(Position {
        basis: i128::MIN,
        ..Position::default()
    }
    .fill(1, 1, 0)
    .is_err());
}

#[kani::proof]
#[kani::unwind(6)]
fn k03_pair_reduction_and_reversal() {
    let price: u8 = kani::any();
    let closed: bool = kani::any();
    let short: bool = kani::any();
    let partial: bool = kani::any();
    let side = if short { -1 } else { 1 };
    let delta = if partial {
        1
    } else if closed {
        2
    } else {
        3
    };
    let first = i128::from(price) + 1;
    let last = first + 3;
    let mut a = Position::default()
        .fill(side, first, 0)
        .unwrap()
        .fill(side, first + 1, 1)
        .unwrap();
    let mut b = Position::default()
        .fill(-side, first, 0)
        .unwrap()
        .fill(-side, first + 1, 1)
        .unwrap();
    a = a.fill(-side * delta, last, -1).unwrap();
    b = b.fill(side * delta, last, -1).unwrap();
    assert_eq!(a.q + b.q, 0);
    assert_eq!(
        a.trading + b.trading + a.funding + b.funding - a.basis - b.basis
            + a.checkpoint
            + b.checkpoint,
        0
    );
}

#[kani::proof]
#[kani::unwind(6)]
fn k04_k17_k18_collection_and_eligibility() {
    let cash: u8 = kani::any();
    let debt: u8 = kani::any();
    let p = Position {
        q: 1,
        basis: (2 + i128::from(debt)) * SCALE,
        ..Position::default()
    };
    let before = Contribution::isolated(p, cash.into()).unwrap();
    let t = collect(p, 2 * SCALE, 0, cash.into(), 0, 0).unwrap();
    let moved = i128::from(cash.min(debt));
    assert_eq!(t.cash + t.pool, cash.into());
    assert_eq!(t.pool, moved);
    assert_eq!(
        Contribution::isolated(t.position, t.cash).unwrap().w,
        before.w
    );
    // Independent operation deltas. Compare T computed from the position
    // at both endpoints with S sourced from actual pool movement.
    let active = |p: Position| p.trading + p.funding + p.q * 2 * SCALE - p.basis + p.checkpoint;
    assert_eq!(active(t.position) - active(p), moved * SCALE);
    assert_eq!(t.pool * SCALE, moved * SCALE);
    let gain = Position {
        q: 1,
        basis: SCALE,
        ..Position::default()
    };
    let credit = fund(gain, 2 * SCALE, 0, cash.into(), 100, 100, 0, false).unwrap();
    assert_eq!(credit.paid, 0);
}

#[kani::proof]
fn k05_external_cash_and_surplus() {
    let cash = u64::from(kani::any::<u8>());
    let sibling = u64::from(kani::any::<u8>());
    let surplus = u64::from(kani::any::<u8>());
    let amount = 1 + u64::from(kani::any::<u8>());
    let allocated = cash + sibling;
    let vault = allocated + surplus;
    let (more, total, physical) =
        crate::settlement::external_cash(cash, allocated, vault, amount, false).unwrap();
    assert_eq!(
        (more, total, physical),
        (cash + amount, allocated + amount, vault + amount)
    );
    let back = crate::settlement::external_cash(more, total, physical, amount, true).unwrap();
    assert_eq!(back, (cash, allocated, vault));
    assert!(crate::settlement::external_cash(cash, allocated, vault, cash + 1, true).is_err());
}
