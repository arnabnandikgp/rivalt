use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
use rivalt_v03_core::resolution::{
    CaseId, DrawBudget, InsuranceBalances, InsuranceReservation, WrittenOffDebt,
};
use rivalt_v03_core::risk::Snapshot;
use rivalt_v03_core::{Position, SCALE};

fn id() -> CaseId {
    CaseId {
        market: 1,
        custody_shard: 0,
        epoch: 1,
        generation: 1,
        obligation: [3; 32],
    }
}
fn source() -> InsuranceBalances {
    InsuranceBalances {
        market: 1,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: 7,
            limit_atoms: 200,
            drawn_atoms: 0,
        },
        insurance_tokens: 207,
        insurance_funded: 200,
        custody_tokens: 80,
        available_units: 50 * SCALE,
        refund_units: 0,
    }
}
fn debt(case: CaseId, face: i128) -> WrittenOffDebt {
    let p = Position {
        trading: 10,
        funding: -face - 10,
        ..Position::default()
    };
    let market = Snapshot {
        price: 100 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let evidence = MarketPolicy {
        market: case.market,
        epoch: case.epoch - 1,
        revision: 1,
        status: SettlementStatus::Normal,
    }
    .observe_isolated(0, p, market)
    .unwrap();
    let (debt, empty, j) = WrittenOffDebt::from_flat_position(case, evidence, p, 0).unwrap();
    assert_eq!(
        (empty, j.claims, j.resources, j.adjustment),
        (Position::default(), face, 0, -face)
    );
    assert!(WrittenOffDebt::from_flat_position(case, evidence, empty, 0).is_err());
    assert!(WrittenOffDebt::from_flat_position(case, evidence, p, 1).is_err());
    debt
}
#[test]
fn two_cases_refund_one_physical_atom_and_keep_exact_source_entitlement() {
    let mut balances = source();
    for (i, carry) in [6 * SCALE / 10, 2 * SCALE / 10].into_iter().enumerate() {
        let case = CaseId {
            generation: i as u64 + 1,
            ..id()
        };
        let cost = 4 * SCALE / 10;
        let (r, held, draw) = InsuranceReservation::draw(case, balances, cost, 7).unwrap();
        assert_eq!(
            (r.held_units(), draw.resources, draw.adjustment),
            (SCALE, SCALE, SCALE)
        );
        assert_eq!(balances.available_units, held.available_units);
        let (closed, after, refund) = r.settle(debt(case, cost), held).unwrap();
        assert_eq!(closed.uncovered_units(), 0);
        assert_eq!(after.refund_units, carry);
        assert_eq!(after.available_units, balances.available_units + cost);
        assert_eq!(refund.resources, -(i as i128) * SCALE);
        assert_eq!(refund.adjustment, refund.resources);
        assert_eq!(after.insurance_tokens - after.insurance_funded, 7);
        balances = after;
    }
    assert_eq!(
        (balances.insurance_funded, balances.custody_tokens),
        (199, 81)
    );
}
#[test]
fn scope_limits_and_single_use_cover() {
    let case = id();
    let face = 20 * SCALE;
    let credit = Position {
        trading: 50 * SCALE,
        ..Position::default()
    };
    let (r, b, _) = InsuranceReservation::draw(case, source(), face, 7).unwrap();
    assert!(r
        .settle(
            debt(
                CaseId {
                    generation: 2,
                    ..case
                },
                face
            ),
            b
        )
        .is_err());
    let (r, b, _) = InsuranceReservation::draw(case, source(), face, 7).unwrap();
    assert!(r
        .settle(debt(case, face), InsuranceBalances { market: 2, ..b })
        .is_err());
    let (r, b, _) = InsuranceReservation::draw(case, source(), face, 7).unwrap();
    let (partial, _, j) = debt(case, face).impair(1, 1, credit, 9 * SCALE).unwrap();
    assert_eq!(
        (j.claims, j.resources, j.adjustment),
        (-9 * SCALE, 0, 9 * SCALE)
    );
    assert!(r.settle(partial, b).is_err());
    assert!(debt(case, face).impair(0, 1, credit, 1).is_err());
    assert!(debt(case, face).impair(1, 2, credit, 1).is_err());
    let (closed, after, _) = debt(case, face).impair(1, 1, credit, face).unwrap();
    assert_eq!(after.trading, 30 * SCALE);
    assert!(closed.impair(1, 1, after, 1).is_err());
    for bad in [
        InsuranceBalances {
            refund_units: SCALE,
            ..source()
        },
        InsuranceBalances {
            custody_tokens: i128::from(u64::MAX),
            ..source()
        },
        InsuranceBalances {
            insurance_funded: 208,
            ..source()
        },
        InsuranceBalances {
            available_units: 80 * SCALE + 1,
            ..source()
        },
        InsuranceBalances {
            custody_shard: 1,
            ..source()
        },
    ] {
        assert!(InsuranceReservation::draw(case, bad, face, 7).is_err());
    }
    assert!(InsuranceReservation::draw(case, source(), 201 * SCALE, 7).is_err());
    assert!(InsuranceReservation::draw(case, source(), face, 6).is_err());
    let (r, b, _) = InsuranceReservation::draw(case, source(), face - 1, 7).unwrap();
    assert!(r.settle(debt(case, face), b).is_err());
}

#[test]
fn refunds_never_restore_gross_allowance_and_only_finalized_epochs_reset_it() {
    let case = id();
    let origin = InsuranceBalances {
        budget: DrawBudget {
            funding_epoch: 9,
            limit_atoms: 60,
            drawn_atoms: 0,
        },
        ..source()
    };
    let (r, b, _) = InsuranceReservation::draw(case, origin, 50 * SCALE, 9).unwrap();
    let (_, b, j) = r.settle(debt(case, 10 * SCALE), b).unwrap();
    assert_eq!(j.resources, -40 * SCALE);
    assert_eq!(b.budget.drawn_atoms, 50);
    assert!(InsuranceReservation::draw(case, b, 30 * SCALE, 9).is_err());
    assert!(InsuranceReservation::draw(case, b, 30 * SCALE, 8).is_err());
    let (r, new, _) = InsuranceReservation::draw(case, b, 30 * SCALE, 10).unwrap();
    assert_eq!(
        new.budget,
        DrawBudget {
            funding_epoch: 10,
            limit_atoms: 60,
            drawn_atoms: 30
        }
    );
    let (_, paid, _) = r.settle(debt(case, 30 * SCALE), new).unwrap();
    assert_eq!(paid.budget, new.budget);
}

#[test]
fn only_funded_gross_allowance_can_cover_an_emergency_deficit() {
    let mut s = source();
    s.insurance_funded = 100;
    s.budget.limit_atoms = 60;
    s.budget.drawn_atoms = 50;
    s.refund_units = SCALE * 6 / 10;
    assert_eq!(s.drawable_atoms(7), Ok(10));
    assert!(s.reserve(10 * SCALE, 7).is_ok());
    assert!(s.reserve(10 * SCALE + 1, 7).is_err());
    assert_eq!(s.drawable_atoms(8), Ok(60));
    assert!(s.reserve(60 * SCALE, 8).is_ok());
    assert!(s.drawable_atoms(6).is_err());
    s.insurance_tokens = 99;
    assert!(s.drawable_atoms(7).is_err());
}
