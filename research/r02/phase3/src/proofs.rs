use super::*;
use rivalt_v03_core::{risk::portfolio_funded, PRICE_QUANTUM};

#[kani::proof]
fn exposure_interval_is_necessary_and_sufficient() {
    let old = i128::from(kani::any::<i8>());
    let cap = u64::from(kani::any::<u8>());
    let total = u64::from(kani::any::<u8>());
    let size = u64::from(kani::any::<u8>());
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
        && (!restricted || old * next >= 0 && next.abs() < old.abs());
    let domain = hard_domain(old, cap, buy, restricted, total);
    assert_eq!(
        expected,
        domain.is_some_and(|(l, h)| (l..=h).contains(&size))
    );
    kani::cover!(expected && old * next < 0, "ordinary reversal");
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
