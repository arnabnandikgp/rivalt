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
        ((2 * SCALE / 5), (3 * SCALE / 5))
    );
    assert_eq!(
        (ok.collections[1].atoms, ok.collections[1].pool_subatoms),
        (2, 2 * SCALE)
    );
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
