use rivalt_v03_core::{
    default::{portfolio_policy, MarketPolicy, SettlementStatus},
    risk::Snapshot,
    Error, Position, BPS, SCALE,
};

fn policy(market: u32, pending: bool) -> MarketPolicy {
    MarketPolicy {
        market,
        status: if pending {
            SettlementStatus::Pending
        } else {
            SettlementStatus::Normal
        },
        epoch: u64::from(pending),
        revision: if pending { 2 } else { 1 },
    }
}
fn mark(price: i128) -> Snapshot {
    Snapshot {
        price: price * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 1000,
    }
}
#[test]
fn verified_isolated_deficit_preserves_all_financial_allocations() {
    let market = policy(1, false);
    let position = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    for cash in [5, 6] {
        assert_eq!(
            market.observe_isolated(cash, position, mark(95)),
            Err(Error::NotInDefault)
        );
    }
    let case = market.observe_isolated(4, position, mark(95)).unwrap();
    assert_eq!((case.deficit, case.policy), (SCALE, policy(1, true)));
    assert_eq!(
        case.policy.observe_isolated(4, position, mark(95)),
        Err(Error::Restricted)
    );
    assert_eq!(
        MarketPolicy {
            epoch: u64::MAX,
            ..market
        }
        .observe_isolated(4, position, mark(95)),
        Err(Error::Arithmetic)
    );
    assert_eq!(
        MarketPolicy {
            revision: u64::MAX,
            ..market
        }
        .observe_isolated(4, position, mark(95)),
        Err(Error::Arithmetic)
    );
    let flat = Position {
        trading: -7 * SCALE,
        ..Position::default()
    };
    assert_eq!(
        market.observe_isolated(5, flat, mark(95)).unwrap().deficit,
        2 * SCALE
    );
}
#[test]
fn doubtful_positive_profit_restricts_without_changing_normal_liquidation_eligibility() {
    // Exact document 01 example. BTC from 150 at 100 and ETH from 50 at 100.
    let legs = [
        (
            0,
            Position::default().fill(1, 150 * SCALE, 0).unwrap(),
            mark(100),
        ),
        (
            1,
            Position::default().fill(1, 50 * SCALE, 0).unwrap(),
            mark(100),
        ),
    ];
    let normal = portfolio_policy(40, 0, &legs, &[policy(0, false), policy(1, false)]).unwrap();
    assert_eq!(normal.normal.surplus_bps, 20 * SCALE * BPS);
    let pending = portfolio_policy(40, 0, &legs, &[policy(0, false), policy(1, true)]).unwrap();
    assert_eq!(pending.normal, normal.normal);
    assert_eq!(
        (
            pending.conservative_equity,
            pending.conservative_surplus_bps,
            pending.normal.eligible
        ),
        (-10 * SCALE, -30 * SCALE * BPS, -10 * SCALE)
    );
    assert!(pending.restricted && pending.normal.surplus_bps > 0);
    assert_eq!(pending.stressed_surplus_bps(10_000), Ok(20 * SCALE * BPS));
    assert_eq!(pending.stressed_surplus_bps(6_000), Ok(0));
    assert_eq!(pending.stressed_surplus_bps(0), Ok(-30 * SCALE * BPS));
    assert!(pending.stressed_surplus_bps(10_001).is_err());
    let unrelated = portfolio_policy(80, 0, &legs[..1], &[policy(0, false)]).unwrap();
    assert!(!unrelated.restricted);
    assert_eq!(unrelated.conservative_surplus_bps, 20 * SCALE * BPS);
    assert_eq!(
        portfolio_policy(40, 0, &legs, &[policy(0, false)]),
        Err(Error::IncompletePortfolio)
    );
    assert_eq!(
        portfolio_policy(40, 0, &legs, &[policy(1, true), policy(0, false)]),
        Err(Error::IncompletePortfolio)
    );
}
#[test]
fn exceptional_valuation_nets_categories_and_includes_flat_claims() {
    for a in -12..=12 {
        for b in -7..=7 {
            let flat = Position {
                trading: a * SCALE,
                funding: b * SCALE,
                ..Position::default()
            };
            let pending =
                portfolio_policy(20, 9, &[(1, flat, mark(100))], &[policy(1, true)]).unwrap();
            assert_eq!(pending.conservative_equity, (20 + (a + b).min(0)) * SCALE);
            assert_eq!(pending.normal.equity, (20 + a + b) * SCALE);
            assert_eq!(pending.normal.eligible, (11 + (a + b).min(0)) * SCALE);
        }
    }
}

#[test]
fn default_uses_the_lanes_exact_funded_remainder() {
    let market = policy(1, false);
    let p = Position {
        funding: -4 * SCALE / 10,
        ..Position::default()
    };
    assert_eq!(
        market.observe_isolated_funded(6 * SCALE / 10, p, mark(1)),
        Err(Error::NotInDefault)
    );
    let p = Position {
        funding: -SCALE,
        ..p
    };
    assert_eq!(
        market
            .observe_isolated_funded(6 * SCALE / 10, p, mark(1))
            .unwrap()
            .deficit,
        4 * SCALE / 10
    );
}

#[test]
fn all_eight_bit_claim_amounts_and_every_recovery_rate_preserve_signed_surplus() {
    use rivalt_v03_core::{default::PolicyHealth, risk::Health};
    for gain in 0..=255i128 {
        let cash = 23 * SCALE;
        let debt = 47 * SCALE;
        let positive = gain * SCALE;
        let maintenance = 125 * SCALE;
        let remaining = cash - debt;
        let normal = Health {
            equity: remaining + positive,
            surplus_bps: (remaining + positive) * BPS - maintenance,
            ..Health::default()
        };
        let book = PolicyHealth {
            normal,
            conservative_equity: remaining,
            conservative_surplus_bps: remaining * BPS - maintenance,
            restricted: true,
        };
        let mut previous = book.conservative_surplus_bps;
        for rate in 0..=10_000u16 {
            let value = book.stressed_surplus_bps(rate).unwrap();
            assert_eq!(
                value,
                cash * BPS - debt * BPS + positive * i128::from(rate) - maintenance
            );
            assert!(previous <= value && value <= normal.surplus_bps);
            previous = value;
        }
    }
}
