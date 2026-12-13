use rivalt_v03_core::{risk::Snapshot, withdrawal::plan, Error, Position, SCALE};

fn market(price: i128, index: i128) -> Snapshot {
    Snapshot {
        price: price * SCALE,
        index: index * SCALE,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

#[test]
fn rebound_preserves_buying_power_until_open_loss_is_separately_collected() {
    let p = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let dip = [(0, p, market(95, 0))];
    assert_eq!(plan(30, 0, 16, &dip).unwrap_err(), Error::Minimum);
    let ok = plan(30, 0, 15, &dip).unwrap();
    assert_eq!(ok.collections[0].position, p);
    assert_eq!(ok.collections[0].atoms, 0);
    assert!(plan(15, 0, 5, &[(0, p, market(100, 0))]).is_ok());
    assert!(plan(15, 0, 6, &[(0, p, market(100, 0))]).is_err());
}

#[test]
fn market_allocations_and_final_fraction_have_independent_sources() {
    let a = Position {
        trading: -(2 * SCALE / 5),
        ..Position::default()
    };
    let b = Position {
        funding: -2 * SCALE,
        ..Position::default()
    };
    let rows = [(2, a, market(20, 0)), (3, b, market(40, 0))];
    let ok = plan(5, 1, 1, &rows).unwrap();
    assert_eq!(ok.available_cash, 2);
    assert_eq!(
        (
            ok.collections[0].pool_subatoms,
            ok.collections[0].dust_subatoms
        ),
        ((2 * SCALE / 5), 0)
    );
    assert_eq!(
        (ok.collections[1].atoms, ok.collections[1].pool_subatoms),
        (2, 2 * SCALE)
    );
    assert_eq!(ok.collections[1].dust_subatoms, 3 * SCALE / 5);
    assert!(plan(5, 1, 2, &rows).is_err());
    assert!(plan(5, 1, 1, &[rows[1], rows[0]]).is_err());
}

#[test]
fn open_funding_tail_is_funded_separately_from_market_dust() {
    let p = Position::default().fill(1, 100 * SCALE, 0).unwrap();
    let rows = [(
        0,
        p,
        Snapshot {
            index: (2 * SCALE / 5),
            ..market(100, 0)
        },
    )];
    assert!(plan(20, 0, 10, &rows).is_err());
    let plan = plan(20, 0, 9, &rows).unwrap();
    assert_eq!(plan.available_cash, 19);
    let row = &plan.collections[0];
    assert_eq!(
        (row.atoms, row.pool_subatoms, row.dust_subatoms),
        (1, (2 * SCALE / 5), (3 * SCALE / 5))
    );
    assert_eq!(
        (row.position.basis, row.position.q, row.position.funding),
        (100 * SCALE, 1, 0)
    );
}

#[test]
fn collect_shared_cash_once_even_when_the_same_keeper_repeats_the_request() {
    use rivalt_v03_core::settlement::collect_portfolio;
    let debt = Position {
        trading: -50 * SCALE,
        ..Default::default()
    };
    let rows = [(1, debt, market(100, 0)), (2, debt, market(120, 0))];
    let (cash, first) = collect_portfolio(63, 3, &rows).unwrap();
    assert_eq!(cash, 3);
    assert_eq!((first[0].atoms, first[1].atoms), (50, 10));
    assert_eq!(
        (first[0].position.trading, first[1].position.trading),
        (0, -40 * SCALE)
    );
    let next = [
        (1, first[0].position, rows[0].2),
        (2, first[1].position, rows[1].2),
    ];
    let (again, second) = collect_portfolio(cash, 3, &next).unwrap();
    assert_eq!(again, 3);
    assert!(second
        .iter()
        .all(|c| c.atoms == 0 && c.pool_subatoms == 0 && c.dust_subatoms == 0));
    assert!(collect_portfolio(63, 3, &[rows[1], rows[0]]).is_err());
}

#[test]
fn permissionless_fraction_needs_a_flat_portfolio_and_funded_unreserved_cash() {
    use rivalt_v03_core::settlement::collect_portfolio;
    let debt = Position {
        funding: -2 * SCALE / 5,
        ..Default::default()
    };
    let open = Position {
        q: 1,
        basis: 100 * SCALE,
        ..Default::default()
    };
    let rows = [(1, debt, market(100, 0)), (2, open, market(100, 0))];
    let (cash, uncollected) = collect_portfolio(2, 1, &rows).unwrap();
    assert_eq!(
        (cash, uncollected[0].atoms, uncollected[0].position.funding),
        (2, 0, -2 * SCALE / 5)
    );
    let (cash, collected) = collect_portfolio(2, 1, &rows[..1]).unwrap();
    assert_eq!(
        (
            cash,
            collected[0].atoms,
            collected[0].pool_subatoms,
            collected[0].dust_subatoms
        ),
        (1, 1, 2 * SCALE / 5, 3 * SCALE / 5)
    );
    let (_, reserved) = collect_portfolio(1, 1, &rows[..1]).unwrap();
    assert_eq!(reserved[0].atoms, 0);
}

#[test]
fn cross_fractional_debts_allocate_in_priority_order_and_round_only_once() {
    use rivalt_v03_core::settlement::collect_portfolio;
    for a in 0..=15 {
        for b in 0..=15 {
            for cash in 0..=3 {
                for reserve in 0..=cash {
                    let unit = SCALE / 10;
                    let rows = [
                        (
                            1,
                            Position {
                                trading: -a * unit,
                                ..Default::default()
                            },
                            market(1, 0),
                        ),
                        (
                            2,
                            Position {
                                funding: -b * unit,
                                ..Default::default()
                            },
                            market(1, 0),
                        ),
                    ];
                    let (left, plan) = collect_portfolio(cash, reserve, &rows).unwrap();
                    let expected = ((a + b + 9) / 10).min(cash - reserve);
                    let btc = a.min(expected * 10);
                    let eth = b.min(expected * 10 - btc);
                    assert_eq!(cash - left, expected);
                    assert_eq!(
                        (plan[0].pool_subatoms, plan[1].pool_subatoms),
                        (btc * unit, eth * unit)
                    );
                    assert_eq!(
                        (plan[0].position.trading, plan[1].position.funding),
                        ((btc - a) * unit, (eth - b) * unit)
                    );
                    assert_eq!(plan.iter().map(|r| r.atoms).sum::<i128>(), expected);
                    assert_eq!(
                        plan.iter()
                            .map(|r| r.dust_subatoms + r.pool_subatoms)
                            .sum::<i128>(),
                        expected * SCALE
                    );
                    if a + b <= (cash - reserve) * 10 {
                        assert!(plan
                            .iter()
                            .all(|r| r.position.trading == 0 && r.position.funding == 0));
                    }
                }
            }
        }
    }
}

#[test]
fn maker_releases_88_at_current_exposure_and_preserves_exclusive_lots() {
    use rivalt_v03_core::withdrawal::{plan_maker_release, MakerLimits};
    let p = Position {
        q: 1,
        basis: 100 * SCALE,
        ..Position::default()
    };
    let plan = |amount, reserved_cash, reserved_base| {
        plan_maker_release(
            0,
            p,
            market(100, 0),
            100,
            0,
            amount,
            MakerLimits {
                base_limit: 5,
                reserved_base,
                reserved_cash,
                stress_bps: 200,
            },
        )
    };
    assert_eq!(plan(88, 0, 0).unwrap().cash, 12);
    assert!(plan(89, 0, 0).is_err());
    assert_eq!(plan(81, 7, 4).unwrap().cash, 19);
    assert!(plan(82, 7, 4).is_err());
    assert!(plan(1, 0, 5).is_err());
    assert!(plan(0, 0, 0).is_err());
}

#[test]
fn maker_release_matches_independent_integer_balance_sheet() {
    use rivalt_v03_core::withdrawal::{plan_maker_release, MakerLimits};
    // Expected values use signed balance sheets in tenths of a quote atom.
    // Each axis is drawn independently, with a reproducible seed.
    let mut seed = 817u32;
    let mut draw = |n: u32| {
        seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
        i128::from((seed >> 12) % n)
    };
    let mut accepts = 0;
    let mut rejections = 0;
    let mut dust_cases = 0;
    for _ in 0..12000 {
        let q = draw(5) - 2;
        let mark = 90 + draw(21);
        let basis = 100 * q;
        let trading = draw(81) - 40;
        let funding = draw(61) - 30;
        let index = draw(11) - 5;
        let fraction = draw(10);
        let cash = 10 + draw(90);
        let reserved = draw(7);
        let amount = 1 + draw(60);
        let cap = 1 + draw(5);
        let held = draw(3);
        let rate = draw(501);
        let signed = trading + funding - q * index;
        let debt = (-signed).max(0);
        let from_fraction = fraction.min(debt % 10);
        let paid_atoms = (debt - from_fraction + 9) / 10;
        let dust = paid_atoms * 10 + from_fraction - debt;
        let left = cash - paid_atoms - amount;
        let funded = left * 10 + fraction - from_fraction;
        let open = (q * mark - basis) * 10;
        let claims = signed.max(0) + open;
        let im = (q.abs() * mark + 9) / 10;
        let stress = (q.abs() * mark * rate + 9999) / 10000;
        let eligible = funded - reserved * 10 + claims.min(0);
        let ok = q.abs() + held <= cap && left >= reserved && eligible >= (im + stress) * 10;
        let unit = SCALE / 10;
        let p = Position {
            q,
            basis: basis * SCALE,
            checkpoint: 0,
            trading: trading * unit,
            funding: funding * unit,
        };
        let snap = Snapshot {
            index: index * unit,
            ..market(mark, 0)
        };
        let result = plan_maker_release(
            12,
            p,
            snap,
            cash as u64,
            (fraction * unit) as u64,
            amount as u64,
            MakerLimits {
                base_limit: cap as u64,
                reserved_base: held as u64,
                reserved_cash: reserved as u64,
                stress_bps: rate as u16,
            },
        );
        assert_eq!(result.is_ok(), ok);
        let Ok(plan) = result else {
            rejections += 1;
            continue;
        };
        accepts += 1;
        dust_cases += i32::from(dust > 0);
        let row = plan.collection;
        assert_eq!(row.position.q, q);
        assert_eq!(row.position.basis, p.basis);
        assert_eq!(row.position.checkpoint, q * snap.index);
        assert_eq!(
            row.position.trading + row.position.funding,
            signed.max(0) * unit
        );
        assert_eq!(
            (i128::from(plan.cash), i128::from(plan.fraction)),
            (left, (fraction - from_fraction) * unit)
        );
        assert_eq!(
            (row.atoms, row.pool_subatoms, row.dust_subatoms),
            (paid_atoms, debt * unit, dust * unit)
        );
        // No exposure moves. Pool receives exactly the increase in signed claims.
        // Root credit, remaining lane cash, settlement and dust exhaust the prior funding.
        assert_eq!(
            row.pool_subatoms,
            row.position.trading + row.position.funding - signed * unit
        );
        assert_eq!(
            cash * SCALE + fraction * unit,
            (amount + left) * SCALE
                + i128::from(plan.fraction)
                + row.pool_subatoms
                + row.dust_subatoms
        );
    }
    assert!(accepts > 1000 && rejections > 1000 && dust_cases > 100);
}
