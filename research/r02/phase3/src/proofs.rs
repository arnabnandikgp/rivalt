use super::*;
use rivalt_v03_core::{risk::portfolio_funded, PRICE_QUANTUM};

#[kani::proof]
fn exposure_interval_is_necessary_and_sufficient() {
    let old = i128::from(kani::any::<i32>());
    kani::assume(old.abs() <= MAX_LOTS);
    let cap = kani::any::<u64>();
    let total = u64::from(kani::any::<u32>());
    kani::assume(total <= 2 * MAX_LOTS as u64);
    let size = u64::from(kani::any::<u32>());
    let buy: bool = kani::any();
    let restricted: bool = kani::any();
    let next = old
        + if buy {
            -i128::from(size)
        } else {
            i128::from(size)
        };
    let expected = size > 0
        && size <= total
        && next.abs() <= i128::from(cap)
        && next.abs() <= MAX_LOTS
        && (!restricted
            || (old >= 0 && next >= 0 || old <= 0 && next <= 0) && next.abs() < old.abs());
    let domain = hard_domain(old, cap, buy, restricted, total);
    assert_eq!(
        expected,
        domain.is_some_and(|(l, h)| (l..=h).contains(&size))
    );
    kani::cover!(
        expected && old.signum() != next.signum() && next != 0 && old != 0,
        "ordinary reversal"
    );
    kani::cover!(expected && restricted && next == 0, "restricted flat close");
    kani::cover!(expected && domain.unwrap().0 > 1, "positive lower bound");
}

#[kani::proof]
#[kani::unwind(6)]
fn cached_cross_health_matches_full_rounded_transition() {
    let buy: bool = kani::any();
    let reversal: bool = kani::any();
    let partial: bool = kani::any();
    let dir = if buy { 1 } else { -1 };
    let delta = dir
        * if reversal {
            3
        } else if partial {
            1
        } else {
            2
        };
    let price = 10 * SCALE + PRICE_QUANTUM;
    let m = Snapshot {
        price,
        index: 3,
        initial_bps: 1234,
        maintenance_bps: 501,
    };
    let p = Position {
        q: -dir * 2,
        basis: -dir * (20 * SCALE + PRICE_QUANTUM),
        checkpoint: 0,
        trading: 7,
        funding: -3,
    };
    let other = Position {
        trading: if kani::any() { SCALE } else { -SCALE },
        ..Position::default()
    };
    let rows = [(0, p, m), (1, other, m)];
    let gross = (delta.abs() * 10 + if kani::any() { 1 } else { 0 }) as u64;
    let account = Participant {
        id: [0; 32],
        cash: 31,
        funded_fraction: (SCALE / 2) as u64,
        reserved: 2,
        extra_risk_reservation: 0,
        base_limit: 5,
        restricted_markets: &[1],
        legs: &rows,
    };
    let cache = Portfolio::prepare(account, 0).unwrap();
    let after = p
        .fill_notional(delta, i128::from(gross) * SCALE, m.index)
        .unwrap();
    let (n, h) = cache.project(delta, gross, 1, after.q);
    let updated = [(0, after, m), rows[1]];
    assert_eq!(n, net(after, m));
    assert_eq!(
        h,
        portfolio_funded(30 * SCALE + SCALE / 2, 2, &updated).unwrap()
    );
    kani::cover!(buy && after.q > 0 && reversal, "funded reversal");
    kani::cover!(!buy && after.q == 0, "flat close");
    kani::cover!(after.q == p.q / 2, "partial reduction");
}

#[kani::proof]
fn complement_interval_covers_every_exact_split() {
    let [a, b, c, d, total, k]: [u32; 6] = kani::any();
    kani::assume(0 < a && a <= b && 0 < c && c <= d);
    let [a, b, c, d, total, k] = [a, b, c, d, total, k].map(u64::from);
    let actual = domain::pair(total, Some((a, b)), Some((c, d)));
    let expected = k <= total && (a..=b).contains(&k) && (c..=d).contains(&(total - k));
    assert_eq!(
        expected,
        actual.is_some_and(|(lo, hi)| (lo..=hi).contains(&k))
    );
    kani::cover!(expected && k == a, "left interval boundary");
    kani::cover!(expected && total - k == d, "complement upper edge");
    kani::cover!(actual.is_none(), "disjoint intervals");
}
