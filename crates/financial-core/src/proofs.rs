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
    kani::cover!(amount > 0 && amount == source);
    kani::cover!(amount > source);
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
    kani::cover!(plan.pool_credit_subatoms > 0 && plan.dust_credit_subatoms > 0);
}

#[kani::proof]
#[kani::unwind(6)]
fn k14_two_legs_with_flat_claim() {
    use crate::risk::{portfolio, virtual_surplus};
    let cash = kani::any::<u8>() & 3;
    let flat_debt = kani::any::<u8>() & 15;
    let split = i8::from(kani::any::<bool>()) * 17 - 8;
    let mark = kani::any::<u8>() & 15;
    let m = snapshot((i128::from(mark) + 1) * PRICE_QUANTUM);
    let a = Position {
        q: 2,
        basis: 40 * PRICE_QUANTUM,
        trading: 5,
        ..Position::default()
    };
    let b = Position {
        q: -1,
        basis: -30 * PRICE_QUANTUM,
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
    kani::cover!(flat_debt > 0 && h.surplus_bps <= 0);
    kani::cover!(flat_debt > 0 && h.surplus_bps > 0);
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
    kani::cover!(short && tick > 0);
    kani::cover!(!short && tick < 0);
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
    kani::cover!(multiple > 0 && tail == 0);
    kani::cover!(multiple > 0 && tail > 0);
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
    let first = (i128::from(price) + 1) * PRICE_QUANTUM;
    let last = first + 3 * PRICE_QUANTUM;
    let mut a = Position::default()
        .fill(side, first, 0)
        .unwrap()
        .fill(side, first + PRICE_QUANTUM, 1)
        .unwrap();
    let mut b = Position::default()
        .fill(-side, first, 0)
        .unwrap()
        .fill(-side, first + PRICE_QUANTUM, 1)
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
    kani::cover!(a.q == 0);
    kani::cover!(partial && a.q == side);
    kani::cover!(a.q == -side);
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
    kani::cover!(debt > cash && moved > 0);
    kani::cover!(debt > 0 && debt <= cash);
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
    kani::cover!(cash == 0 && sibling > 0 && surplus > 0);
}

#[kani::proof]
#[kani::unwind(6)]
fn k21_actual_winning_page_required() {
    use crate::routing::*;
    let n = u64::from(kani::any::<u8>());
    let short: bool = kani::any();
    let sign = if short { -1 } else { 1 };
    let price = (i128::from(n) + 1) * PRICE_QUANTUM;
    let before = Position::default().fill(sign, price, 0).unwrap();
    let after = before.fill(-2 * sign, price, 0).unwrap();
    let old = destination(1, 0, 1, before, 1).unwrap().unwrap();
    let actual = destination(1, 0, 1, after, 1).unwrap().unwrap();
    let required = [Some(old), Some(actual)];
    assert_ne!(old.short, actual.short);
    assert_eq!(
        check_winning_pages(&required, &[old]),
        Err(MissingPreparedPage(actual))
    );
    assert!(check_winning_pages(&required, &[old, actual]).is_ok());
    kani::cover!(old.short && !actual.short);
    kani::cover!(!old.short && actual.short);
}

/// The two authenticated winning positions may occupy the same physical page.
/// Prove page coverage independently of the financial arithmetic that chooses them.
#[kani::proof]
#[kani::unwind(8)]
fn k21_two_winners_and_shared_destination() {
    use crate::routing::*;
    let shard: u16 = kani::any();
    let page: i64 = kani::any();
    let first = PageId {
        market: 7,
        shard,
        short: true,
        page,
    };
    let second = PageId {
        shard: kani::any(),
        page: kani::any(),
        ..first
    };
    let old = PageId {
        short: false,
        ..first
    };
    let required = [Some(old), Some(first), Some(second)];
    assert!(check_winning_pages(&required, &[old, first, second]).is_ok());
    assert_eq!(
        check_winning_pages(&required, &[old, first]).is_ok(),
        first == second
    );
    assert_eq!(
        check_winning_pages(&required, &[first, second]),
        Err(MissingPreparedPage(old))
    );
    kani::cover!(
        first == second && page < 0,
        "shared physical destination at a negative page"
    );
    kani::cover!(
        first != second,
        "distinct winning destinations both required"
    );
}

#[kani::proof]
#[kani::unwind(6)]
fn k21_signed_allocation_and_aggregate_fee() {
    use crate::routing::*;
    let gross = u64::from(kani::any::<u8>()) + 1;
    let third: bool = kani::any();
    let buy: bool = kani::any();
    let selected = if third { 2 } else { 1 };
    let ids = [1, 2, 3].map(|id| Candidate {
        id,
        authority_epoch: 1,
        shape_epoch: 1,
        control_epoch: 1,
        depth_epoch: 1,
    });
    let mut quotes = ids.map(|candidate| Quote {
        candidate,
        live: true,
        lots: 0,
        gross_atoms: 0,
    });
    quotes[0].lots = 1;
    quotes[0].gross_atoms = gross;
    quotes[selected].lots = 1;
    quotes[selected].gross_atoms = gross;
    let net = if buy { 2 * gross + 1 } else { 2 * gross - 1 };
    let mut limits = Limits {
        candidates: ids,
        buy,
        quantity: 2,
        all_in: net,
        max_fee: 1,
        execution: Execution::Best,
    };
    assert_eq!(
        limits.check(quotes).unwrap(),
        RouteTotals {
            gross_atoms: 2 * gross,
            fee_atoms: 1,
            all_in_atoms: net
        }
    );
    limits.max_fee = 0;
    assert!(limits.check(quotes).is_err());
    limits.max_fee = 1;
    quotes[selected].candidate.id = 4;
    assert!(limits.check(quotes).is_err());
    kani::cover!(buy && third && gross > 1);
    kani::cover!(!buy && !third && gross > 1);
}

#[kani::proof]
#[kani::unwind(6)]
fn k06_funded_post_admission_and_capacity() {
    use crate::routing::*;
    let lots = i128::from(kani::any::<u8>() % 4) + 1;
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    let cash = u64::from(kani::any::<u8>());
    let reserved = u64::from(kani::any::<u8>());
    let candidate = Candidate {
        id: 1,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    };
    let limits = Limits {
        candidates: [candidate],
        buy: sign > 0,
        quantity: lots as u64,
        all_in: if sign > 0 { 1000 } else { 0 },
        max_fee: 1,
        execution: Execution::Best,
    };
    let snap = crate::risk::Snapshot {
        price: 20 * SCALE,
        index: 0,
        initial_bps: 5000,
        maintenance_bps: 2500,
    };
    let legs = [(0, Position::default(), snap)];
    let trader = Participant {
        id: [0; 32],
        cash,
        funded_fraction: 0,
        reserved,
        extra_risk_reservation: 0,
        restricted_markets: &[],
        base_limit: 4,
        legs: &legs,
    };
    let maker_cash = u64::from(kani::any::<u8>());
    let maker = Participant {
        id: [1; 32],
        cash: maker_cash,
        funded_fraction: 0,
        reserved: 0,
        extra_risk_reservation: 0,
        restricted_markets: &[],
        base_limit: 4,
        legs: &legs,
    };
    let quote = Quote {
        candidate,
        live: true,
        lots: lots as u64,
        gross_atoms: 20 * lots as u64,
    };
    let result = plan_route(0, 200, &limits, [quote], trader, [maker]);
    kani::cover!(result.is_ok() && lots == 4 && reserved > 0);
    kani::cover!(result.is_err() && cash > reserved && maker_cash == 0);
    if i128::from(cash) >= i128::from(reserved) + 1 + 10 * lots
        && i128::from(maker_cash) >= 10 * lots + (2 * lots + 4) / 5
    {
        let ok = result.unwrap();
        assert_eq!(ok.trader.cash, cash - 1);
        assert_eq!(ok.trader.position.q, sign * lots);
        let matched = ok.makers[0].unwrap();
        assert_eq!(matched.position.q, -sign * lots);
        assert_eq!(matched.cash, maker_cash);
        assert_eq!(
            ok.trader.after.eligible,
            i128::from(cash - reserved - 1) * SCALE
        );
    } else {
        assert!(result.is_err());
    }
}

#[kani::proof]
#[kani::unwind(5)]
fn withdrawal_keeps_open_basis_and_settles_funding() {
    let loss = i128::from(kani::any::<u8>() % 8);
    let due = i128::from(kani::any::<u8>() % 4);
    let reserve = i128::from(kani::any::<u8>() % 4);
    let before = Position {
        q: 1,
        basis: 100 * SCALE,
        ..Position::default()
    };
    let snap = crate::risk::Snapshot {
        price: (100 - loss) * SCALE,
        index: due * SCALE,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let rows = [(0, before, snap)];
    let capacity = 30 - loss - due - reserve - 10;
    let accepted = crate::withdrawal::plan(30, reserve, capacity, &rows).unwrap();
    let c = &accepted.collections[0];
    assert_eq!(c.position.basis, 100 * SCALE);
    assert_eq!(
        (c.position.q, c.position.trading, c.position.funding),
        (1, 0, 0)
    );
    assert_eq!(c.position.checkpoint, due * SCALE);
    assert_eq!(accepted.available_cash, 30 - due);
    assert_eq!(
        (c.atoms, c.pool_subatoms, c.dust_subatoms),
        (due, due * SCALE, 0)
    );
    assert!(crate::withdrawal::plan(30, reserve, capacity + 1, &rows).is_err());
    kani::cover!(loss > 0 && due > 0 && reserve > 0 && capacity > 0);
}

#[kani::proof]
#[kani::unwind(5)]
fn withdrawal_open_fraction_conserves_pool_and_dust() {
    let debt = 1 + i128::from(kani::any::<u16>());
    let p = Position {
        q: 1,
        basis: 100 * SCALE,
        ..Position::default()
    };
    let m = crate::risk::Snapshot {
        price: 100 * SCALE,
        index: debt,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let ok = crate::withdrawal::plan(20, 0, 9, &[(0, p, m)]).unwrap();
    let row = &ok.collections[0];
    assert_eq!(ok.available_cash, 19);
    assert_eq!(
        (row.pool_subatoms, row.dust_subatoms, row.atoms),
        (debt, SCALE - debt, 1)
    );
    assert_eq!(
        (
            row.position.q,
            row.position.basis,
            row.position.checkpoint,
            row.position.funding
        ),
        (1, p.basis, debt, 0)
    );
    assert!(crate::withdrawal::plan(20, 0, 10, &[(0, p, m)]).is_err());
    kani::cover!(row.pool_subatoms > 0 && row.dust_subatoms > 0 && ok.available_cash == 19);
}

#[kani::proof]
#[kani::unwind(4)]
fn k07_common_boundary_index_and_rotating_holders() {
    use crate::funding::{accrued, epoch_increment, Accumulation, Index, RATE_SCALE};
    let size = i128::from(kani::any::<u8>() % 8 + 1);
    let units = i128::from(kani::any::<u8>() % 9 + 1);
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    // Exact hourly increment at P=8 is units/80 accounting subatoms.
    let weighted = sign * units * (RATE_SCALE / 80) * 3600;
    let change = epoch_increment(
        8,
        Accumulation {
            weighted_rate: weighted,
            covered_seconds: 3600,
        },
        3600,
        10_000,
    )
    .unwrap();
    let zero = Index { epoch: 3, ticks: 0 };
    let first = zero.advance(3, change).unwrap();
    let second = first.advance(4, change).unwrap();
    assert!(first.advance(3, change).is_err());
    let first_long = accrued(size, 0, first.ticks).unwrap();
    let second_long = accrued(size, size * first.ticks, second.ticks).unwrap();
    let short = accrued(-size, 0, second.ticks).unwrap();
    assert_eq!(change.ticks, sign * units * 12_500);
    assert_eq!(first_long, second_long);
    assert_eq!(first_long + second_long + short, 0);
    assert_ne!(short, 0);
    kani::cover!(first_long < 0 && second_long < 0 && short > 0);
    kani::cover!(first_long > 0 && second_long > 0 && short < 0);
}

#[kani::proof]
#[kani::unwind(8)]
fn k07_epoch_due_and_bounded_catchup() {
    use crate::funding::*;
    let cfg = Schedule {
        seconds: 60,
        max_hold: 10,
        grace: 10,
        boundary_age: 5,
        cap_bps: 100,
    };
    let mut e = Epoch::empty(100, Index { epoch: 4, ticks: 1 }).unwrap();
    let report = Premium {
        rate: RATE_SCALE / 1000,
        remainder: 0,
        denominator: 1,
    };
    for i in 0..4 {
        e = e.sample(cfg, 4, i as u64, 100 + 10 * i, report).unwrap();
    }
    let timely = Some(BoundaryMark {
        price: 48_000,
        published_at: 155,
        accepted_at: 159,
    });
    // A sparse epoch cannot charge funding, even with an authentic boundary mark.
    assert!(e.finalize(cfg, 4, 169, timely).is_err());
    let degraded = e.finalize(cfg, 4, 170, timely).unwrap();
    assert_eq!(
        (
            degraded.outcome,
            degraded.observed.covered_seconds,
            degraded.increment.ticks
        ),
        (Outcome::InsufficientCoverage, 40, 0)
    );
    let covered = e.sample(cfg, 4, 4, 140, report).unwrap();
    let available = kani::any::<bool>();
    let mark = if available { timely } else { None };
    assert!(covered.finalize(cfg, 4, 159, mark).is_err());
    assert_eq!(covered.finalize(cfg, 4, 160, mark).is_ok(), available);
    let result = covered.finalize(cfg, 4, 300, mark).unwrap();
    assert_eq!(result.observed.covered_seconds, 50);
    assert_eq!(result.next.start, 160);
    assert_eq!(result.next.index.epoch, 5);
    assert_eq!(result.next.last, None);
    assert_eq!(result.increment.ticks, if available { 100_000 } else { 0 });
    assert!(result.next.finalize(cfg, 4, 300, mark).is_err());
    let catchup = result.next.finalize(cfg, 5, 300, None).unwrap();
    assert_eq!(catchup.next.start, 220);
    assert_eq!(catchup.next.index.ticks, result.next.index.ticks);
    kani::cover!(available && result.increment.ticks > 0);
    kani::cover!(!available && result.increment.ticks == 0);
}

#[cfg(feature = "fine-index")]
#[kani::proof]
#[kani::unwind(6)]
fn fine_funding_holder_transfer_preserves_claims_and_health() {
    let increment = 1 + i128::from(kani::any::<u8>());
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    let quantity = 3 * sign;
    let mark = 100 * SCALE;
    let start = Position::default();
    let first = start.fill(quantity, mark, 0).unwrap();
    let contra = start.fill(-quantity, mark, 0).unwrap();
    let exited = first.fill(-quantity, mark, increment).unwrap();
    let joined = start.fill(quantity, mark, increment).unwrap();
    let last = 2 * increment;
    let settled = joined.realize_funding(last).unwrap();
    let opposed = contra.realize_funding(last).unwrap();
    let charge = quantity * increment;
    assert_eq!(
        (exited.q, exited.funding, exited.checkpoint),
        (0, -charge, 0)
    );
    assert_eq!((settled.funding, opposed.funding), (-charge, 2 * charge));
    assert_eq!(exited.funding + settled.funding + opposed.funding, 0);
    let snapshot = Snapshot {
        index: last,
        ..snapshot(mark)
    };
    let health = |p| crate::risk::portfolio(50, 0, &[(1, p, snapshot)]).unwrap();
    assert_eq!(health(joined), health(settled));
    assert_eq!(health(settled).equity, 50 * SCALE - charge);
    assert_eq!(
        Contribution::isolated(joined, 50).unwrap().w,
        Contribution::isolated(settled, 50).unwrap().w
    );
    kani::cover!(quantity > 0 && settled.funding < 0);
    kani::cover!(quantity < 0 && settled.funding > 0);
}

#[kani::proof]
fn k09_interval_classification_matches_bounded_members() {
    use crate::risk::{classify_interval, Breach};
    let long: bool = kani::any();
    // A signed two-lot position can have a half-quantum key within this interval.
    let side = if long { 1_i128 } else { -1 };
    let q = side * 2;
    let origin: i8 = kani::any();
    kani::assume((-3..=3).contains(&origin));
    let lower = i128::from(origin) * PRICE_QUANTUM;
    let step: u8 = kani::any();
    kani::assume(step < 4);
    let w = side * (2 * lower + i128::from(step) * PRICE_QUANTUM);
    let price: u8 = kani::any();
    kani::assume((1..=4).contains(&price));
    let funding: i8 = kani::any();
    kani::assume((-4..=4).contains(&funding));
    let fractional: bool = kani::any();
    let mark = Snapshot {
        price: i128::from(price) * PRICE_QUANTUM,
        index: i128::from(funding) * PRICE_QUANTUM,
        maintenance_bps: if fractional { 1250 } else { 0 },
        initial_bps: 2500,
    };
    let classification = classify_interval(long, lower, lower + 2 * PRICE_QUANTUM, mark).unwrap();
    let exact = (q * (mark.price - mark.index) - w) * BPS - 2 * mark.price * mark.maintenance_bps;
    match classification {
        Breach::Safe => assert!(exact > 0),
        Breach::Full => assert!(exact <= 0),
        Breach::Boundary => {}
    }
    kani::cover!(
        classification == Breach::Full,
        "reachable wholly eligible interval"
    );
    kani::cover!(
        classification == Breach::Boundary && exact <= 0,
        "reachable eligible boundary member"
    );
    kani::cover!(
        classification == Breach::Boundary && exact > 0,
        "reachable healthy boundary member"
    );
    kani::cover!(
        classification == Breach::Safe,
        "reachable wholly healthy interval"
    );
}

#[kani::proof]
#[kani::unwind(5)]
fn k08_move_remove_and_reoccupy_primary_cohort() {
    use crate::cohort::{Cohort, Error as CellError};
    let side = if kani::any::<bool>() { 1_i128 } else { -1_i128 };
    let a_size = 1 + i128::from(kani::any::<u8>() % 8);
    let b_size = 1 + i128::from(kani::any::<u8>() % 8);
    let a = Contribution {
        q: side * a_size,
        w: i128::from(kani::any::<i8>()),
        cash: i128::from(kani::any::<u8>()),
    };
    let b = Contribution {
        q: side * b_size,
        w: i128::from(kani::any::<i8>()),
        cash: i128::from(kani::any::<u8>()),
    };
    let cap = (a_size + b_size) as u64;
    let offset = kani::any::<u8>() % 64;
    let prior = kani::any::<u64>() & !(1u64 << offset);
    let first = Cohort::default().insert(a, cap).unwrap();
    let both = first.insert(b, cap).unwrap();
    assert_eq!(
        (both.members, both.q, both.w, both.cash),
        (2, a.q + b.q, a.w + b.w, (a.cash + b.cash) as u128)
    );
    assert_eq!(first.insert(b, cap - 1), Err(CellError::BaseCapacity));
    assert_eq!(
        both.remove(a, first.generation + 1),
        Err(CellError::Membership)
    );
    let occupied = both.occupancy(prior, offset).unwrap();
    assert_eq!(occupied, prior | 1u64 << offset);
    let one = both.remove(b, both.generation).unwrap();
    assert_eq!(one, first);
    let empty = one.remove(a, one.generation).unwrap();
    assert_eq!((empty.members, empty.q, empty.w, empty.cash), (0, 0, 0, 0));
    assert_eq!(empty.occupancy(occupied, offset).unwrap(), prior);
    let moved = Contribution { q: -a.q, ..a };
    let other = Cohort::default().insert(moved, cap).unwrap();
    assert_eq!(other.q, -a.q);
    let reused = empty.insert(a, cap).unwrap();
    assert_eq!(reused.generation, first.generation + 1);
    assert_eq!(
        reused.remove(a, first.generation),
        Err(CellError::Membership)
    );
    kani::cover!(reused.generation > first.generation && offset == 63 && side < 0);
}

#[kani::proof]
#[kani::unwind(4)]
fn k08_shared_cell_batch_keeps_the_resident_generation() {
    use crate::cohort::{Cohort, MemberChange};
    let sign = if kani::any::<bool>() { 1_i128 } else { -1_i128 };
    let a = Contribution {
        q: sign * 2,
        w: i128::from(kani::any::<i8>()),
        cash: i128::from(kani::any::<u8>()),
    };
    let b = Contribution {
        q: sign * 3,
        w: i128::from(kani::any::<i8>()),
        cash: i128::from(kani::any::<u8>()),
    };
    let a1 = Contribution {
        q: sign * 4,
        w: a.w + 1,
        cash: a.cash + 2,
    };
    let b1 = Contribution {
        q: sign,
        w: b.w - 3,
        cash: b.cash,
    };
    let initial = Cohort::default()
        .insert(a, 5)
        .unwrap()
        .insert(b, 5)
        .unwrap();
    let ca = MemberChange {
        before: Some((a, 1)),
        after: Some(a1),
    };
    let cb = MemberChange {
        before: Some((b, 1)),
        after: Some(b1),
    };
    let changes = if kani::any::<bool>() {
        [ca, cb]
    } else {
        [cb, ca]
    };
    let after = initial.apply(&changes, 5).unwrap();
    assert_eq!(
        (
            after.members,
            after.q,
            after.w,
            after.cash,
            after.generation
        ),
        (2, sign * 5, a1.w + b1.w, (a1.cash + b1.cash) as u128, 1)
    );
    assert!(initial.apply(&changes, 4).is_err());
    kani::cover!(sign < 0 && after.members == 2);
    kani::cover!(sign > 0 && after.members == 2);
}

#[kani::proof]
#[kani::unwind(6)]
fn k20_default_valuation_keeps_negative_obligations_and_normal_health() {
    use crate::default::{portfolio_policy, MarketPolicy, SettlementStatus};
    let cash = i128::from(kani::any::<u8>());
    let btc = i128::from(kani::any::<i8>()) * SCALE;
    let eth = i128::from(kani::any::<i8>()) * SCALE;
    let position = Position {
        trading: eth,
        ..Position::default()
    };
    let m = snapshot(SCALE);
    let a = MarketPolicy {
        market: 0,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let b = MarketPolicy {
        market: 1,
        status: SettlementStatus::Pending,
        epoch: 1,
        revision: 2,
    };
    let legs = [
        (
            0,
            Position {
                trading: btc,
                ..Position::default()
            },
            m,
        ),
        (1, position, m),
    ];
    let result = portfolio_policy(cash, 0, &legs, &[a, b]).unwrap();
    assert_eq!(result.conservative_equity, cash * SCALE + btc + eth.min(0));
    assert_eq!(result.normal.equity, cash * SCALE + btc + eth);
    assert!(result.conservative_surplus_bps <= result.normal.surplus_bps);
    kani::cover!(result.conservative_surplus_bps < 0 && result.normal.surplus_bps > 0);
    kani::cover!(eth < 0 && result.conservative_equity == result.normal.equity);
}

#[kani::proof]
#[kani::unwind(6)]
fn k20_isolated_evidence_requires_strict_negative_equity() {
    use crate::default::{MarketPolicy, SettlementStatus};
    let cash = i128::from(kani::any::<u8>());
    let debt = i128::from(kani::any::<u8>());
    let p = Position {
        trading: -debt * SCALE,
        ..Position::default()
    };
    let policy = MarketPolicy {
        market: 1,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let result = policy.observe_isolated(cash, p, snapshot(SCALE));
    if debt > cash {
        let case = result.unwrap();
        assert_eq!(case.deficit, (debt - cash) * SCALE);
        assert_eq!(case.policy.epoch, 1);
        assert_eq!(case.policy.revision, 2);
        assert!(case
            .policy
            .observe_isolated(cash, p, snapshot(SCALE))
            .is_err());
    } else {
        assert_eq!(result, Err(Error::NotInDefault));
    }
    kani::cover!(debt > cash);
    kani::cover!(debt == cash);
}

#[kani::proof]
#[kani::unwind(34)]
fn k17_insurance_source_refund_and_exclusive_market_cash() {
    use crate::default::{DefaultEvidence, MarketPolicy, SettlementStatus};
    use crate::resolution::{
        CaseId, DrawBudget, InsuranceBalances, InsuranceReservation, WrittenOffDebt,
    };
    // Tenths of an atom expose fractional loss, reserve overestimation and whole carry release.
    let tenths = i128::from(kani::any::<u8>() % 30) + 1;
    let face = tenths * (SCALE / 10);
    let excess = i128::from(kani::any::<u8>() % 15) * (SCALE / 10);
    let carry = i128::from(kani::any::<u8>() % 10) * (SCALE / 10);
    let cap = i128::from(kani::any::<u8>() % 8);
    let id = CaseId {
        market: 1,
        custody_shard: 0,
        epoch: 1,
        obligation: [2; 32],
        generation: 3,
    };
    let policy = MarketPolicy {
        market: 1,
        epoch: 1,
        revision: 2,
        status: SettlementStatus::Pending,
    };
    let evidence = DefaultEvidence {
        policy,
        deficit: face,
    };
    let before = InsuranceBalances {
        market: 1,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: 1,
            limit_atoms: cap,
            drawn_atoms: 0,
        },
        insurance_tokens: 12,
        insurance_funded: 5,
        custody_tokens: 9,
        available_units: 3 * SCALE,
        refund_units: carry,
    };
    let atoms = (face + excess + SCALE - 1) / SCALE;
    let result = InsuranceReservation::draw(id, before, face + excess, 1);
    if atoms > cap || atoms > 5 {
        assert!(result.is_err());
        kani::cover!(true, "bounded source or cap refuses the full draw");
        return;
    }
    let (reserve, drawn, draw) = result.unwrap();
    let position = Position {
        funding: -face,
        ..Position::default()
    };
    let (debt, empty, writeoff) =
        WrittenOffDebt::from_flat_position(id, evidence, position, 0).unwrap();
    assert_eq!(
        draw.resources,
        (before.insurance_tokens - drawn.insurance_tokens) * SCALE
    );
    assert_eq!(draw.adjustment, draw.resources);
    assert_eq!(writeoff.claims, empty.funding - position.funding);
    assert!(WrittenOffDebt::from_flat_position(id, evidence, empty, 0).is_err());
    let (closed, after, refund) = reserve.settle(debt, drawn).unwrap();
    assert_eq!(closed.uncovered_units(), 0);
    assert_eq!(after.budget.drawn_atoms, atoms);
    assert!(closed
        .impair(
            1,
            1,
            Position {
                trading: face,
                ..empty
            },
            face
        )
        .is_err());
    assert_eq!(
        before.insurance_tokens + before.custody_tokens,
        after.insurance_tokens + after.custody_tokens
    );
    assert_eq!(
        before.insurance_tokens - before.insurance_funded,
        after.insurance_tokens - after.insurance_funded
    );
    assert_eq!(after.available_units - before.available_units, face);
    assert_eq!(
        before.insurance_funded * SCALE + carry,
        after.insurance_funded * SCALE + after.refund_units + face
    );
    assert_eq!(after.refund_units, (carry + atoms * SCALE - face) % SCALE);
    assert_eq!(
        refund.resources,
        (after.custody_tokens - drawn.custody_tokens) * SCALE
    );
    assert_eq!(
        draw.adjustment + writeoff.adjustment + refund.adjustment,
        after.refund_units - carry
    );
    kani::cover!(
        refund.adjustment < 0 && after.refund_units > 0,
        "whole source refund and protected fractional carry"
    );
    kani::cover!(
        refund.adjustment == 0 && face < SCALE,
        "small funded deficit retains source-owned fraction"
    );
}

#[kani::proof]
#[kani::unwind(6)]
fn k17_impairment_spends_only_unfunded_credit_and_remaining_deficit() {
    use crate::default::{DefaultEvidence, MarketPolicy, SettlementStatus};
    use crate::resolution::{CaseId, WrittenOffDebt};
    let face = i128::from(kani::any::<u8>()) + 1;
    let credit = i128::from(kani::any::<u8>());
    let payment = i128::from(kani::any::<u8>());
    let id = CaseId {
        market: 1,
        custody_shard: 0,
        epoch: 1,
        obligation: [2; 32],
        generation: 3,
    };
    let evidence = DefaultEvidence {
        policy: MarketPolicy {
            market: 1,
            epoch: 1,
            revision: 2,
            status: SettlementStatus::Pending,
        },
        deficit: face,
    };
    let (debt, _, writeoff) = WrittenOffDebt::from_flat_position(
        id,
        evidence,
        Position {
            trading: -face,
            ..Position::default()
        },
        0,
    )
    .unwrap();
    let original = Position {
        trading: -3,
        funding: credit + 3,
        ..Position::default()
    };
    let result = debt.impair(1, 1, original, payment);
    if payment > 0 && payment <= face && payment <= credit {
        let (remaining, after, loss) = result.unwrap();
        assert_eq!(after.trading + after.funding, credit - payment);
        assert_eq!(loss.claims, -payment);
        assert_eq!(loss.resources, 0);
        assert_eq!(
            writeoff.adjustment + loss.adjustment,
            -remaining.uncovered_units()
        );
        let over = remaining.uncovered_units() + 1;
        assert!(remaining.impair(1, 1, original, over).is_err());
        kani::cover!(
            payment < face,
            "partial impairment consumes only its verified budget"
        );
        kani::cover!(
            payment == face,
            "complete impairment exhausts the obligation"
        );
    } else {
        assert!(result.is_err());
        kani::cover!(credit < payment, "unfunded credit is a finite bound");
    }
}

#[kani::proof]
#[kani::unwind(6)]
fn k17_gross_insurance_limit_only_rolls_at_finalized_funding_epoch() {
    use crate::resolution::{CaseId, DrawBudget, InsuranceBalances, InsuranceReservation};
    let spent = i128::from(kani::any::<u8>() % 61);
    let draw = i128::from(kani::any::<u8>() % 64) + 1;
    let finalized = u64::from(kani::any::<u8>() % 3);
    let id = CaseId {
        market: 3,
        custody_shard: 0,
        epoch: 19,
        obligation: [2; 32],
        generation: 1,
    };
    let balances = InsuranceBalances {
        market: 3,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: 1,
            limit_atoms: 60,
            drawn_atoms: spent,
        },
        insurance_tokens: 100,
        insurance_funded: 100,
        custody_tokens: 0,
        available_units: 0,
        refund_units: 0,
    };
    let result = InsuranceReservation::draw(id, balances, draw * SCALE, finalized);
    let gross = if finalized == 1 { spent + draw } else { draw };
    if finalized < 1 || gross > 60 {
        assert!(result.is_err());
    } else {
        let (_, after, _) = result.unwrap();
        assert_eq!(after.budget.funding_epoch, finalized);
        assert_eq!(after.budget.drawn_atoms, gross);
        kani::cover!(
            finalized == 2 && spent + draw > 60,
            "only the finalized next epoch admits this draw"
        );
    }
    kani::cover!(
        finalized == 1 && spent + draw > 60,
        "gross use in the same epoch refuses the second draw"
    );
    kani::cover!(
        finalized == 0,
        "an older funding snapshot cannot revive the allowance"
    );
}

#[kani::proof]
fn k10_individual_funded_residual_keeps_exact_remainder() {
    use crate::takeover::credit_residual;
    // One arbitrary subatom amount within the atom and an earlier owner's carry.
    // Explicitly include exact zero and the single-unit boundary in both profiles.
    let part = i128::from(kani::any::<u8>()) * (SCALE / 256);
    let edge = if kani::any() { SCALE - 1 } else { 0 };
    let whole = i128::from(kani::any::<u8>());
    let credit = credit_residual(edge, whole * SCALE + part).unwrap();
    assert!(credit.retained_units >= 0 && credit.retained_units < SCALE);
    assert_eq!(
        credit.credit_atoms * SCALE + credit.retained_units,
        edge + whole * SCALE + part
    );
    kani::cover!(
        credit.credit_atoms == whole + 1 && credit.retained_units > 0,
        "the same owner's fractions pay an extra whole atom"
    );
    kani::cover!(
        credit.credit_atoms == 0 && credit.retained_units > 0,
        "positive residual fully backed below one atom"
    );
    kani::cover!(
        credit.credit_atoms == whole && credit.retained_units == 0 && whole > 0,
        "exact whole-atom payout"
    );
}

#[kani::proof]
#[kani::unwind(5)]
fn k06_individual_takeover_exact_health_and_committed_receiver() {
    use crate::takeover::{value, Receiver};
    let price = if kani::any() {
        95 * SCALE
    } else if kani::any() {
        906 * SCALE / 10
    } else {
        90 * SCALE
    };
    let snapshot = Snapshot {
        price,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let trader = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let net = kani::any::<bool>();
    let back_position = if net {
        Position::default().fill(-1, 100 * SCALE, 0).unwrap()
    } else {
        Position::default()
    };
    let cash = i128::from(kani::any::<u8>() % 16);
    let reserved_base = i128::from(kani::any::<bool>());
    let receiver = Receiver {
        position: back_position,
        committed_cash: cash,
        reserved_cash: 0,
        max_base: 1,
        reserved_base,
        stress_atoms: 2,
    };
    let result = value(1, snapshot, trader, 10, 0, receiver);
    let post_q = if net { 0 } else { 1 };
    let im = if net {
        0
    } else if price == 90 * SCALE {
        9
    } else {
        10
    };
    let equity = price - 90 * SCALE;
    let breached = equity * 20 <= price;
    assert_eq!(
        result.is_ok(),
        breached && post_q + reserved_base <= 1 && cash >= im + 2
    );
    if let Ok(plan) = result {
        assert_eq!(plan.transferred, 1);
        assert_eq!(plan.trader_closed().q, 0);
        assert_eq!(plan.receiver_after.q, post_q);
        assert_eq!(plan.equity, equity);
        assert_eq!(plan.trader_closed().trading, price - 100 * SCALE);
        kani::cover!(
            net && plan.receiver_after.trading > 0,
            "funded receiver nets its short at the same price"
        );
        kani::cover!(
            !net && plan.equity > 0 && plan.equity < SCALE,
            "actual transfer with subatom trader residual"
        );
        kani::cover!(plan.equity == 0, "full takeover at bankruptcy");
    }
    kani::cover!(
        breached && !net && reserved_base == 1 && cash >= im + 2 && result.is_err(),
        "existing reservation excludes second takeover"
    );
    kani::cover!(
        breached && reserved_base == 0 && cash < im + 2 && result.is_err(),
        "insufficient committed capital"
    );
    kani::cover!(
        !breached && cash >= im + 2 && reserved_base == 0 && result.is_err(),
        "healthy trader cannot be forced out"
    );
}

#[kani::proof]
#[kani::unwind(5)]
fn k20_individual_takeover_preserves_frozen_positive_claim() {
    use crate::default::{MarketPolicy, SettlementStatus};
    use crate::takeover::{value, Receiver};
    let cash = i128::from(kani::any::<u8>() % 4);
    let claim = 1 + i128::from(kani::any::<u8>()) * (SCALE / 256);
    let pool = i128::from(kani::any::<u8>() % 3) * SCALE;
    let s = Snapshot {
        price: 100 * SCALE,
        index: 90 * SCALE - claim,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let trader = Position::default().fill(1, 10 * SCALE, 0).unwrap();
    let receiver = Receiver {
        position: Position::default(),
        committed_cash: 12,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 2,
    };
    let v = value(1, s, trader, cash, 0, receiver).unwrap();
    let frozen = v
        .allocate(
            MarketPolicy {
                market: 1,
                epoch: 1,
                revision: 2,
                status: SettlementStatus::Pending,
            },
            pool,
            0,
        )
        .unwrap();
    assert_eq!(frozen.trader_flat.q, 0);
    assert_eq!(
        frozen.trader_flat.trading + frozen.trader_flat.funding,
        claim
    );
    assert_eq!(frozen.trader_residual.credit_atoms, cash);
    assert_eq!(frozen.trader_residual.retained_units, 0);
    assert_eq!(frozen.pool_units, pool);
    assert_eq!(frozen.frozen_claim_epoch, Some(1));
    assert_eq!(
        (
            frozen.journal.claims,
            frozen.journal.resources,
            frozen.journal.adjustment
        ),
        (0, 0, 0)
    );
    kani::cover!(
        pool >= claim && cash > 0,
        "frozen claim remains unpaid even with sufficient funded pool"
    );
    kani::cover!(
        pool == 0 && cash > 0,
        "market shortfall does not seize funded trader cash"
    );
}

#[kani::proof]
#[kani::unwind(6)]
fn individual_funded_lane_fraction_matches_membership_and_own_loss() {
    use crate::{
        cohort::FundedCohort,
        risk::{portfolio_funded, FundedContribution},
        settlement::collect_lane_fraction,
    };
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    let fraction = i128::from(kani::any::<u8>() % 10) * SCALE / 10;
    let owed = i128::from(kani::any::<u8>() % 11) * SCALE / 10;
    let cash = 5 * SCALE + fraction;
    let mark = 100 * SCALE;
    let snapshot = crate::risk::Snapshot {
        price: mark,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let p = Position {
        q: sign,
        basis: sign * mark,
        ..Position::default()
    };
    let h = portfolio_funded(cash, 0, &[(1, p, snapshot)]).unwrap();
    let member = FundedContribution::from_funded(p, cash).unwrap();
    assert_eq!(h.surplus_bps, fraction * 10_000);
    assert_eq!(member.surplus_bps(snapshot).unwrap(), h.surplus_bps);
    let cell = FundedCohort::default().insert(member, 1).unwrap();
    assert_eq!(cell.cash, cash as u128);
    let debt = if kani::any::<bool>() {
        Position {
            trading: -owed,
            ..p
        }
    } else {
        Position {
            funding: -owed,
            ..p
        }
    };
    let (after, remaining, journal) = collect_lane_fraction(debt, fraction).unwrap();
    assert_eq!(after.trading + after.funding, -owed + owed.min(fraction));
    assert_eq!(remaining, fraction - owed.min(fraction));
    assert_eq!(journal.resources, fraction - remaining);
    assert_eq!(journal.adjustment, 0);
    kani::cover!(fraction > 0 && owed > fraction);
    kani::cover!(fraction > owed && owed > 0);
    kani::cover!(fraction == 0 && h.surplus_bps == 0);
}

#[kani::proof]
#[kani::unwind(5)]
fn individual_flat_lane_exhausts_only_own_funds_before_insurance() {
    use crate::settlement::collect_isolated_lane;
    let cash = i128::from(kani::any::<u8>() % 4);
    let reserved = if kani::any::<bool>() { cash } else { 0 };
    let fraction = i128::from(kani::any::<u8>() % 10) * SCALE / 10;
    let due = i128::from(kani::any::<u8>() % 41) * SCALE / 10;
    let position = Position {
        trading: -due,
        ..Position::default()
    };
    let (m, remainder) =
        collect_isolated_lane(1, position, snapshot(SCALE), cash, reserved, fraction).unwrap();
    let funds = (cash - reserved) * SCALE + fraction;
    assert_eq!(m.pool_subatoms, due.min(funds));
    assert_eq!(m.position.trading, -due + m.pool_subatoms);
    assert_eq!(
        m.atoms * SCALE + fraction - remainder,
        m.pool_subatoms + m.dust_subatoms
    );
    assert!(m.atoms <= cash - reserved && (0..SCALE).contains(&m.dust_subatoms));
    kani::cover!(m.dust_subatoms > 0 && fraction > 0);
    kani::cover!(m.position.trading < 0 && reserved > 0 && fraction > 0);
    kani::cover!(m.pool_subatoms > 0 && m.atoms == 0 && remainder > 0);
}

#[kani::proof]
fn k19_receipt_signed_mixed_reserves_and_source_refund() {
    use crate::{cohort::FundedCohort, receipt::Receipt};
    // At P=2005 the four-lot member's key is in [1980,2005] and the
    // 21-lot member's key is in [2005,2010). Both fit the [1980,2010) cohort.
    let credit = i128::from(kani::any::<u8>() % 101) * SCALE;
    let debt = i128::from(kani::any::<u8>() % 105) * SCALE;
    let reversed = kani::any::<bool>();
    let cell = FundedCohort {
        members: 2,
        generation: 1,
        q: 25,
        w: 25 * 2005 * SCALE - credit + debt,
        cash: (200 * SCALE) as u128,
    };
    let s = Snapshot {
        price: 2005 * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let (receipt, entry) =
        Receipt::commit(cell, 1980 * SCALE, 2010 * SCALE, s, 50 * SCALE, 125).unwrap();
    let r = receipt.reserves();
    assert_eq!(entry.claims, 200 * SCALE);
    assert_eq!(entry.adjustment, 125 * SCALE);
    assert_eq!(entry.resources, 325 * SCALE);
    assert!(r.claim_units >= credit && r.refund_units >= 125 * SCALE - debt);
    assert_eq!(
        r.available_units + r.claim_units + r.refund_units,
        375 * SCALE
    );
    let (first, last) = if reversed {
        (-debt, credit)
    } else {
        (credit, -debt)
    };
    let (left, d1) = receipt.materialize(first).unwrap();
    assert_eq!(left.signed_remaining(), last);
    assert!(left.finalize(0).is_err());
    let (empty, d2) = left.materialize(last).unwrap();
    assert_eq!(empty.remaining(), 0);
    assert_eq!(d1.claims + d2.claims, debt - credit);
    assert_eq!(d1.adjustment + d2.adjustment, -debt);
    assert_eq!(d1.resources + d2.resources, -credit);
    let done = empty.finalize(0).unwrap();
    assert_eq!(done.refund_atoms, 125 - debt / SCALE);
    assert_eq!(
        r.available_units + done.release_units,
        250 * SCALE + debt - credit
    );
    assert_eq!(
        entry.adjustment + d1.adjustment + d2.adjustment + done.journal.adjustment,
        0
    );
    assert!(empty.materialize(0).is_err());
    kani::cover!(credit > 0 && debt > 0 && !reversed);
    kani::cover!(credit > 0 && debt > 0 && reversed);
    kani::cover!(credit == 0 && debt > 0);
    kani::cover!(credit > 0 && debt == 0);
}

#[kani::proof]
#[kani::unwind(5)]
fn k11_collective_custody_is_split_per_position() {
    use crate::{cohort::FundedMemberChange, receipt::CohortCash, risk::FundedContribution};
    let cash_a = i128::from(kani::any::<u8>() % 4);
    let cash_b = i128::from(kani::any::<u8>() % 4);
    let frac_a = i128::from(kani::any::<u8>() % 10) * SCALE / 10;
    let frac_b = i128::from(kani::any::<u8>() % 10) * SCALE / 10;
    let a = cash_a * SCALE + frac_a;
    let b = cash_b * SCALE + frac_b;
    let change = |cash| FundedMemberChange {
        before: None,
        after: Some(FundedContribution { cash, q: 1, w: 0 }),
    };
    let book = CohortCash {
        units: 0,
        whole_atoms: 0,
    }
    .after_movements(0, 2, &[change(a), change(b)])
    .unwrap();
    assert_eq!(book.units, a + b);
    assert_eq!(i128::from(book.whole_atoms), cash_a + cash_b);
    let (active, held) = book.reclassify(2, 60, 8, 3).unwrap();
    assert_eq!(active + held, 71);
    assert_eq!(
        i128::from(held - 8) * SCALE + frac_a + frac_b,
        book.units + 3 * SCALE
    );
    kani::cover!(frac_a + frac_b >= SCALE);
    kani::cover!(frac_a + frac_b == 0 && cash_a > 0);
    kani::cover!(frac_a + frac_b > 0 && frac_a + frac_b < SCALE);
}

#[kani::proof]
fn k12_frozen_member_generation_is_consumed_once() {
    use crate::{
        cohort::FundedCohort,
        default::{MarketPolicy, SettlementStatus},
        receipt::{Closure, FrozenMember, Generation},
        takeover::Receiver,
    };
    let id = Generation {
        market: 2,
        custody_shard: 0,
        risk_shard: 1,
        short: false,
        page: 1,
        offset: 2,
        incarnation: 1,
        generation: 3,
    };
    let p = Position {
        q: 1,
        basis: 2005 * SCALE,
        ..Position::default()
    };
    let units = i128::from(kani::any::<u8>() % 10) * SCALE / 10;
    let cell = FundedCohort {
        members: 1,
        q: 1,
        w: 2005 * SCALE - units,
        cash: units as u128,
        generation: 3,
    };
    let snap = Snapshot {
        price: 2005 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let receiver = Receiver {
        position: Position::default(),
        committed_cash: 500,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 0,
    };
    let policy = MarketPolicy {
        market: 2,
        status: SettlementStatus::Normal,
        revision: 1,
        epoch: 0,
    };
    let (mut closure, _) = Closure::plan(
        id,
        30 * SCALE,
        cell,
        snap,
        policy,
        receiver,
        0,
        130 * SCALE,
        5,
    )
    .unwrap();
    let mut m = Some(FrozenMember {
        origin: id,
        position: p,
        funded_units: units,
        reserved_atoms: 0,
    });
    if kani::any::<bool>() {
        let mut foreign = m;
        foreign.as_mut().unwrap().origin.generation += 1;
        let before = closure;
        assert!(closure.materialize(&mut foreign).is_err());
        assert!(foreign.is_some());
        assert_eq!(closure, before);
        kani::cover!(units > 0);
    }
    let (paid, _) = closure.materialize(&mut m).unwrap();
    assert_eq!(paid, units);
    assert!(m.is_none() && closure.receipt.remaining() == 0);
    assert!(closure.materialize(&mut m).is_err());
    assert_eq!(closure.receipt.finalize(0).unwrap().refund_atoms, 5);
    kani::cover!(paid > 0);
    kani::cover!(paid == 0);
}

#[kani::proof]
fn k10_collective_single_sign_bounds_are_exact() {
    use crate::receipt::Bounds;
    let short = kani::any::<bool>();
    let above = kani::any::<bool>();
    let lower = (if above { 100 } else { 96 }) * SCALE;
    let key1 = lower + i128::from(kani::any::<u8>() % 4) * SCALE;
    let key2 = lower + i128::from(kani::any::<u8>() % 4) * SCALE;
    let sign = if short { -1 } else { 1 };
    let s = Snapshot {
        price: 100 * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let e1 = sign * (s.price - key1);
    let e2 = 2 * sign * (s.price - key2);
    let b = Bounds::from_interval(
        3 * sign,
        sign * (key1 + 2 * key2),
        lower,
        lower + 4 * SCALE,
        s,
    )
    .unwrap();
    assert!(b.exact_deficit);
    assert_eq!(b.claims, e1.max(0) + e2.max(0));
    assert_eq!(b.deficit, (-e1).max(0) + (-e2).max(0));
    assert_eq!(b.equity, e1 + e2);
    kani::cover!(short && b.deficit > 0);
    kani::cover!(short && b.claims > 0);
    kani::cover!(!short && b.deficit > 0);
    kani::cover!(!short && b.claims > 0);
}

#[kani::proof]
#[kani::unwind(5)]
fn k11_collective_only_transfers_with_a_funded_receiver_and_full_reserves() {
    use crate::{
        cohort::FundedCohort,
        default::{MarketPolicy, SettlementStatus},
        receipt::{Closure, Generation},
        takeover::Receiver,
    };
    let previous = if kani::any::<bool>() { -1 } else { 0 };
    let capacity = if kani::any::<bool>() { 3 } else { 1 };
    let available = if kani::any::<bool>() { 20 } else { 100 };
    let insured = if kani::any::<bool>() { 6 } else { 5 };
    let cash = if kani::any::<bool>() { 1 } else { 10 };
    let snapshot = Snapshot {
        price: 101 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let receiver = Receiver {
        position: Position {
            q: previous,
            basis: previous * 105 * SCALE,
            ..Position::default()
        },
        committed_cash: available,
        reserved_cash: 0,
        max_base: capacity,
        reserved_base: 0,
        stress_atoms: 0,
    };
    let cell = FundedCohort {
        members: 2,
        generation: 1,
        q: 2,
        w: 202 * SCALE,
        cash: (cash * SCALE) as u128,
    };
    let origin = Generation {
        market: 1,
        custody_shard: 0,
        risk_shard: 0,
        short: false,
        page: 0,
        offset: 25,
        incarnation: 1,
        generation: 1,
    };
    let policy = MarketPolicy {
        market: 1,
        revision: 1,
        status: SettlementStatus::Normal,
        epoch: 0,
    };
    let result = Closure::plan(
        origin,
        4 * SCALE,
        cell,
        snapshot,
        policy,
        receiver,
        0,
        0,
        insured,
    );
    // At 101 within [100,104), Dmax=6 and Rmax=2. The entire draw stays refundable.
    let expected_q = previous + cell.q;
    let admitted = expected_q <= capacity
        && available >= (expected_q * 101 + 9) / 10
        && insured >= 6
        && cash >= 2;
    assert_eq!(result.is_ok(), admitted);
    if let Ok((closure, _)) = result {
        assert_eq!(closure.receiver_after.q, expected_q);
        assert_eq!(closure.receipt.reserves().draw_atoms, 6);
        assert_eq!(closure.receipt.bounds().equity, 0);
        kani::cover!(previous < 0);
        kani::cover!(previous == 0);
    } else {
        kani::cover!(capacity == 1 && previous == 0);
        kani::cover!(insured == 5);
        kani::cover!(cash == 1);
    }
}

#[kani::proof]
fn k13_full_adl_only_reallocates_available_opposing_profit() {
    use crate::adl::full_pair;
    use crate::risk::Snapshot;
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    let lots = if kani::any::<bool>() { 3 } else { 1 };
    let funded = i128::from(kani::any::<u8>() % 5) * SCALE + i128::from(kani::any::<bool>());
    let price_move = i128::from(kani::any::<u8>() % 4);
    let price = (100 - sign * price_move) * SCALE;
    let index = i128::from(kani::any::<bool>()) * sign;
    let before = Position {
        q: sign * lots,
        basis: sign * lots * 100 * SCALE,
        ..Position::default()
    };
    let same_quantity = kani::any::<bool>();
    let other_q = if same_quantity {
        -before.q
    } else {
        -2 * before.q
    };
    let other_cost = i128::from(kani::any::<i8>() % 3) * SCALE;
    let opposite = Position {
        q: other_q,
        basis: other_q * 100 * SCALE,
        trading: -other_cost,
        ..Position::default()
    };
    let observed_loss = lots * price_move * SCALE + sign * lots * index;
    let deficit = observed_loss - funded;
    let open_gain = lots * price_move * SCALE;
    let eligible = same_quantity && deficit > 0 && open_gain >= deficit && funded >= other_cost;
    let snapshot = Snapshot {
        price,
        index,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let plan = full_pair(snapshot, before, funded, opposite, 7 * SCALE);
    assert_eq!(plan.is_ok(), eligible);
    if let Ok(plan) = plan {
        assert_eq!(plan.closed_lots, lots);
        assert_eq!(before.q + opposite.q, 0);
        assert_eq!(plan.opposite_after.q, 0);
        assert_eq!(
            plan.aggregate_notional,
            100 * lots * SCALE - sign * (funded - sign * lots * index)
        );
        assert_eq!(plan.sacrificed_profit, deficit);
        assert_eq!(
            plan.opposite_after.trading + plan.opposite_after.funding,
            funded - other_cost
        );
        assert_eq!(plan.collected_units, funded);
        assert_eq!(plan.pool_after, 7 * SCALE + funded);
        assert_eq!(
            (
                plan.journal.claims,
                plan.journal.resources,
                plan.journal.adjustment
            ),
            (funded, funded, 0)
        );
        kani::cover!(sign > 0 && plan.aggregate_notional % lots != 0);
        kani::cover!(sign < 0 && plan.aggregate_notional % lots != 0);
        kani::cover!(plan.sacrificed_profit > 0 && funded == 0);
    } else {
        kani::cover!(!same_quantity);
        kani::cover!(same_quantity && deficit > 0 && funded < other_cost);
        kani::cover!(
            same_quantity && deficit > open_gain && funded >= other_cost && other_cost < 0
        );
        kani::cover!(same_quantity && deficit <= 0);
    }
}

#[kani::proof]
fn k20_def06_entire_recovery_range_retains_open_profit_and_debt() {
    use crate::default::{portfolio_policy, MarketPolicy, SettlementStatus};
    let recovery = kani::any::<u16>();
    kani::assume(recovery <= 10_000);
    let mark = crate::risk::Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 1000,
    };
    let legs = [
        (
            0,
            Position {
                q: 1,
                basis: 150 * SCALE,
                ..Position::default()
            },
            mark,
        ),
        (
            1,
            Position {
                q: 1,
                basis: 50 * SCALE,
                ..Position::default()
            },
            mark,
        ),
    ];
    let policies = [
        MarketPolicy {
            market: 0,
            status: SettlementStatus::Normal,
            epoch: 0,
            revision: 1,
        },
        MarketPolicy {
            market: 1,
            status: SettlementStatus::Pending,
            epoch: 1,
            revision: 2,
        },
    ];
    let observed = portfolio_policy(40, 0, &legs, &policies).unwrap();
    let h = observed.stressed_surplus_bps(recovery).unwrap();
    assert_eq!(h, (50 * i128::from(recovery) - 30 * BPS) * SCALE);
    assert_eq!(observed.normal.eligible, -10 * SCALE);
    assert_eq!(observed.normal.surplus_bps, 20 * BPS * SCALE);
    kani::cover!(h < 0);
    kani::cover!(h == 0 && recovery == 6000);
    kani::cover!(h > 0);
}

// The full portfolio harness above proves the cash/claim decomposition. This
// check holds funded equity independent of the affected amount at each endpoint.
fn check_recovery_window<const GAIN: i128>() {
    use crate::default::PolicyHealth;
    use crate::risk::Health;
    let floor = i128::from(kani::any::<i32>());
    let lower = kani::any::<u16>();
    let higher = kani::any::<u16>();
    kani::assume(lower <= higher && higher <= 10_000);
    let valued = PolicyHealth {
        normal: Health {
            equity: GAIN,
            surplus_bps: floor + GAIN * BPS,
            ..Health::default()
        },
        conservative_equity: 0,
        conservative_surplus_bps: floor,
        restricted: true,
    };
    let low = valued.stressed_surplus_bps(lower).unwrap();
    let high = valued.stressed_surplus_bps(higher).unwrap();
    assert_eq!(low, floor + i128::from(lower) * GAIN);
    assert_eq!(high, floor + i128::from(higher) * GAIN);
    assert!(floor <= low && low <= high && high <= valued.normal.surplus_bps);
    kani::cover!(
        (GAIN > 0 && low < 0 && high > 0 && higher < 10_000)
            || (GAIN == 0 && floor < 0 && low == high)
    );
}

#[kani::proof]
fn k20_ordered_rates_on_signed_surplus() {
    check_recovery_window::<0>();
    check_recovery_window::<1>();
    check_recovery_window::<7>();
    check_recovery_window::<255>();
}

#[kani::proof]
fn k20_recovery_valuation_interpolates_only_withheld_claims() {
    use crate::default::PolicyHealth;
    use crate::risk::Health;
    // The portfolio proof establishes the exact withheld sum. Vary that sum and
    // the remaining surplus independently, including books with negative equity.
    let withheld = i128::from(kani::any::<u8>());
    let remaining = i128::from(kani::any::<i16>());
    // A free signed lower endpoint subsumes every individual maintenance/cash
    // combination in the specified bounded portfolio, including fractional margin.
    let floor = i128::from(kani::any::<i32>());
    let recovery = kani::any::<u16>();
    kani::assume(recovery <= 10_000);
    let face = remaining + withheld;
    let normal = Health {
        equity: face,
        surplus_bps: floor + withheld * BPS,
        ..Health::default()
    };
    let valued = PolicyHealth {
        normal,
        conservative_equity: remaining,
        conservative_surplus_bps: floor,
        restricted: true,
    };
    let difference = valued.normal.equity - valued.conservative_equity;
    assert_eq!(difference, withheld);
    // Use the proven endpoint relationship when verifying the checked rate product.
    kani::assume(difference == withheld);
    let observed = valued.stressed_surplus_bps(recovery).unwrap();
    // Prove the financial identity independently of the bound on the positive product.
    // Signed translation retains order; the companion harness checks the product interval.
    assert_eq!(observed, floor + withheld * i128::from(recovery));
    kani::cover!(withheld > 0 && floor < 0 && observed > 0 && recovery < 10_000);
    kani::cover!(withheld == 0 && observed < 0);
}

#[kani::proof]
fn k20_recovery_product_is_monotone() {
    let withheld = u32::from(kani::any::<u8>());
    let rate = kani::any::<u16>();
    kani::assume(rate < 10_000);
    let low = withheld * u32::from(rate);
    let next = withheld * (u32::from(rate) + 1);
    // Every adjacent pair differs by the same nonnegative amount. Induction
    // covers every ordered pair, including the last step from 9999 to 10000.
    assert_eq!(next - low, withheld);
    kani::cover!(withheld > 0 && rate == 9999 && next > low);
    kani::cover!(withheld == 0 && next == low);
}

#[kani::proof]
#[kani::unwind(6)]
fn k14_cross_step_stops_at_first_positive_normal_maintenance() {
    use crate::cross_liquidation::{evaluate, Action};
    use crate::default::{MarketPolicy, SettlementStatus};
    let cash = i128::from(kani::any::<u8>());
    kani::assume(cash <= 100);
    let sign = if kani::any::<bool>() { 1 } else { -1 };
    let q = 10 * sign;
    let m = Snapshot {
        maintenance_bps: 500,
        initial_bps: 1000,
        ..snapshot(100 * SCALE)
    };
    let rows = [(
        1,
        Position {
            q,
            basis: q * m.price,
            ..Position::default()
        },
        m,
    )];
    let policy = [MarketPolicy {
        market: 1,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    }];
    let decision = evaluate(cash, 0, &rows, &policy, 10).unwrap();
    let surplus = cash * SCALE * BPS - 10 * m.price * m.maintenance_bps;
    assert_eq!(decision.health.normal.surplus_bps, surplus);
    match decision.action {
        Action::Recovered => {
            assert!(surplus > 0);
            kani::cover!(cash < 100);
        }
        Action::Transfer { market, lots } => {
            let count = lots * sign;
            let relief = m.price * m.maintenance_bps;
            assert!(surplus <= 0 && market == 1 && count >= 1 && count <= 10);
            assert!(surplus + (count - 1) * relief <= 0);
            assert!(count == 10 || surplus + count * relief > 0);
            kani::cover!(count == 1 && sign > 0);
            kani::cover!(count > 1 && count < 10 && sign < 0);
            kani::cover!(count == 10);
        }
        Action::Flat => panic!("live lots cannot be classified as flat"),
    }
}

#[kani::proof]
fn k15_terminal_order_releases_only_its_funded_reservation_once() {
    use crate::intents::{Order, Status};
    let risk = u64::from(kani::any::<u8>());
    let fee = u64::from(kani::any::<u8>()) + 1;
    let sibling = u64::from(kani::any::<u8>());
    let lots = u64::from(kani::any::<u8>()) + 1;
    let total = risk + fee + sibling;
    let order = Order::place(lots, risk, fee, 1, total).unwrap();
    let fill = kani::any::<bool>();
    let (next, remaining) = if fill {
        order.full_fill(1, 1, lots, 1, total).unwrap()
    } else {
        order.cancel(1, total, false).unwrap()
    };
    assert_eq!(remaining, sibling);
    assert_eq!(next.remaining, 0);
    assert_eq!(next.held().unwrap(), 0);
    assert_eq!(next.revision, 2);
    assert_eq!(
        next.status,
        if fill {
            Status::Filled
        } else {
            Status::Cancelled
        }
    );
    assert!(next.full_fill(2, 1, lots, 1, remaining).is_err());
    assert!(next.cancel(2, remaining, false).is_err());
    assert!(order.full_fill(1, 2, lots, 1, total).is_err());
    assert!(order.cancel(0, total, false).is_err());
    kani::cover!(fill && risk > 0 && sibling > 0);
    kani::cover!(!fill && risk > 0 && sibling > 0);
    kani::cover!(fill && risk == 0 && fee == 1 && sibling == 0);
}

#[kani::proof]
fn k15_partial_reservations_round_from_original_and_ignore_fill_partition() {
    use crate::intents::{Order, Status};
    let risk = u64::from(kani::any::<u8>());
    let sibling = u64::from(kani::any::<u8>());
    let order = Order::place(4, risk, 4, 1, risk + 4).unwrap();
    let total = risk + 4 + sibling;
    let (three, a) = order.fill(1, 1, 1, 1, total, true).unwrap();
    let (two, b) = three.fill(2, 1, 1, 1, a, true).unwrap();
    let (direct, c) = order.fill(1, 1, 2, 2, total, true).unwrap();
    assert_eq!(two.held().unwrap(), direct.held().unwrap());
    assert_eq!(b, c);
    assert_eq!(b, sibling + (risk + 1) / 2 + 2);
    assert_eq!(two.remaining, 2);
    assert_eq!(two.status, Status::Open);
    assert!(two.fill(2, 1, 2, 1, b, true).is_err());
    assert!(order.fill(1, 1, 1, 1, total, false).is_err());
    let (done, rest) = two.fill(3, 1, 2, 1, b, true).unwrap();
    assert_eq!((done.status, rest), (Status::Filled, sibling));
    kani::cover!(risk % 2 == 1 && sibling > 0);
    kani::cover!(risk == 2 && three.risk_atoms == 2 && two.risk_atoms == 1);
}

#[kani::proof]
#[kani::unwind(6)]
fn k17_cross_fractional_debts_share_atomic_backing() {
    let a = if kani::any() {
        SCALE / 2
    } else {
        2 * SCALE / 5
    };
    let b = if kani::any() {
        3 * SCALE / 5
    } else {
        SCALE / 2
    };
    let rows = [
        (
            1,
            Position {
                trading: -a,
                ..Default::default()
            },
            snapshot(SCALE),
        ),
        (
            2,
            Position {
                funding: -b,
                ..Default::default()
            },
            snapshot(SCALE),
        ),
    ];
    let (cash, plan) = settlement::collect_portfolio(1, 0, &rows).unwrap();
    let paid = b.min(SCALE - a);
    assert_eq!(cash, 0);
    assert_eq!((plan[0].pool_subatoms, plan[1].pool_subatoms), (a, paid));
    assert_eq!(plan[1].dust_subatoms, SCALE - a - paid);
    assert_eq!(plan[0].dust_subatoms, 0);
    assert_eq!(plan[0].atoms + plan[1].atoms, 1);
    assert_eq!(
        (plan[0].position.trading, plan[1].position.funding),
        (0, paid - b)
    );
    kani::cover!(a + b < SCALE && plan[1].dust_subatoms > 0);
    kani::cover!(a + b == SCALE);
    kani::cover!(a + b > SCALE && plan[1].position.funding < 0);
}
/// Mirrors Pilot.validMove with a widened sum, independent of checked_add.
#[kani::proof]
#[kani::unwind(6)]
fn fv07_full_width_funded_move() {
    let (s, d, n) = (kani::any::<u64>(), kani::any::<u64>(), kani::any::<u64>());
    let credit = u128::from(d) + u128::from(n);
    let admitted = s <= MAX_CASH as u64 && n > 0 && n <= s && credit <= MAX_CASH as u128;
    let result = crate::settlement::move_funded(s, d, n);
    if admitted {
        let (left, right) = result.unwrap();
        assert_eq!(left, s - n);
        assert_eq!(u128::from(right), credit);
    } else {
        assert_eq!(result, Err(Error::Bounds));
    }
    kani::cover!(admitted && n == s);
    kani::cover!(credit > u128::from(u64::MAX));
}

/// Positive and zero payouts, insufficient minimum, cash capacity and restriction.
/// Flat, whole, trading-only claims. See formal/Rivalt/Pilot.lean.
#[kani::proof]
#[kani::unwind(6)]
fn fv07_flat_funding() {
    let amount = || i128::from(kani::any::<u16>());
    let claim = i128::from(kani::any::<u8>());
    let pool = amount();
    let cash = if kani::any() {
        MAX_CASH - amount()
    } else {
        amount()
    };
    let request = amount();
    let minimum = amount();
    let restricted = kani::any();
    let position = Position {
        trading: claim * SCALE,
        ..Position::default()
    };
    let result = fund(position, SCALE, 0, cash, pool, request, minimum, restricted);
    let paid = claim.min(pool).min(request);
    let admitted = !restricted && minimum <= paid && cash + paid <= MAX_CASH;
    if admitted {
        let t = result.unwrap();
        assert_eq!(t.paid, paid);
        assert_eq!(t.cash, cash + paid);
        assert_eq!(t.pool, pool - paid);
        assert_eq!(t.position.trading, (claim - paid) * SCALE);
        assert_eq!(t.position.funding, 0);
        assert_eq!(t.journal.claims, -paid * SCALE);
        assert_eq!(t.journal.resources, -paid * SCALE);
        assert_eq!(t.journal.adjustment, 0);
    } else {
        assert!(result.is_err());
    }
    kani::cover!(admitted && paid > 0 && paid < claim);
    kani::cover!(admitted && paid == claim && claim > 0);
    kani::cover!(!restricted && minimum <= paid && cash + paid > MAX_CASH);
}
/// FV07B. Widen the balances before computing the final signed equations.
/// The adapter still has to include fee and settlement allocations.
#[kani::proof]
fn fv07b_cash_widths() {
    let cash: u64 = kani::any();
    let active: u64 = kani::any();
    let vault: u64 = kani::any();
    let amount: u64 = kani::any();
    let withdraw: bool = kani::any();
    let delta = if withdraw {
        -i128::from(amount)
    } else {
        i128::from(amount)
    };
    let next = (
        i128::from(cash) + delta,
        i128::from(active) + delta,
        i128::from(vault) + delta,
    );
    let valid = amount > 0
        && cash <= active
        && active <= vault
        && i128::from(active) <= MAX_CASH
        && next.0 >= 0
        && next.1 <= MAX_CASH
        && next.2 <= i128::from(u64::MAX);
    let out = crate::settlement::external_cash(cash, active, vault, amount, withdraw);
    assert_eq!(out.is_ok(), valid);
    if let Ok((c, a, v)) = out {
        assert_eq!((i128::from(c), i128::from(a), i128::from(v)), next);
        assert_eq!(a - c, active - cash);
        assert_eq!(v - a, vault - active);
    }
    kani::cover!(valid && withdraw && cash == amount);
    kani::cover!(valid && !withdraw && next.1 == MAX_CASH);
    kani::cover!(
        !valid && !withdraw && vault == u64::MAX && active == 0 && cash == 0 && amount == 1
    );
}
