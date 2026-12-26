#![cfg(feature = "unified")]
use rivalt_v03_core::{
    capacity::*,
    default::{MarketPolicy, SettlementStatus},
    resolution::{DrawBudget, InsuranceBalances},
    risk::Snapshot,
    takeover::{ExitNotice, Receiver},
    Error, Position, SCALE,
};
fn lane(market: u32, id: u8, q: i128, cash: i128, exit: Option<i64>) -> Lane {
    Lane {
        market,
        position: [id; 32],
        fraction: 0,
        notice: ExitNotice::from_deadline(exit).unwrap(),
        receiver: Receiver {
            position: Position::default(),
            committed_cash: cash,
            reserved_cash: 0,
            max_base: q,
            reserved_base: 0,
            stress_atoms: 2,
        },
    }
}
fn book(market: u32, lanes: &[Lane]) -> Book<'_> {
    let loss = |id: u8, lots: i128, cash, price, time| Loss {
        account: [id + market as u8 * 10; 32],
        position: Position::default().fill(-lots, 1000 * SCALE, 0).unwrap(),
        funded_units: cash * SCALE,
        snapshot: Snapshot {
            price: price * SCALE,
            index: 0,
            maintenance_bps: 500,
            initial_bps: 1000,
        },
        time,
    };
    Book {
        vault: [market as u8 + 30; 32],
        lanes,
        finalized_epoch: 3,
        policy: MarketPolicy {
            market,
            status: SettlementStatus::Normal,
            epoch: 0,
            revision: 1,
        },
        insurance: InsuranceBalances {
            market,
            custody_shard: 0,
            budget: DrawBudget {
                funding_epoch: 3,
                limit_atoms: 600,
                drawn_atoms: 300,
            },
            insurance_tokens: 1500,
            insurance_funded: 500,
            custody_tokens: 10000,
            available_units: 0,
            refund_units: 0,
        },
        losses: [loss(1, 4, 400, 1120, 1), loss(2, 1, 100, 1310, 2)],
    }
}

#[test]
fn simultaneous_books_preserve_the_larger_cash_buffer_and_count_each_draw_once() {
    let btc = [lane(0, 4, 6, 1500, None), lane(0, 5, 4, 1000, None)];
    let eth = [lane(1, 14, 6, 1500, None), lane(1, 15, 4, 1000, None)];
    let p = plan_capacity(&[book(0, &btc), book(1, &eth)]).unwrap();
    for (i, x) in p.iter().enumerate() {
        assert_eq!(
            x.assignments,
            [Some([4 + i as u8 * 10; 32]), Some([5 + i as u8 * 10; 32])]
        );
        assert_eq!(
            (
                x.drawn_atoms,
                x.remaining_drawable_atoms,
                x.unassigned_lots,
                x.uncovered_units
            ),
            (290, 10, 0, 0)
        );
        assert!(x.lowest_surplus_bps.unwrap() > 0);
    }
    let mut duplicate = book(1, &eth);
    duplicate.vault = book(0, &btc).vault;
    assert_eq!(
        plan_capacity(&[book(0, &btc), duplicate]),
        Err(Error::Restricted)
    );
    let shared = [lane(1, 4, 1, 1000, None)];
    assert_eq!(
        plan_capacity(&[book(0, &btc), book(1, &shared)]),
        Err(Error::Restricted)
    );
}

#[test]
fn notice_and_gross_exhaustion_leave_the_second_position_visible() {
    for exit in [None, Some(2), Some(3)] {
        let lanes = [lane(0, 4, 6, 1500, None), lane(0, 5, 4, 1000, exit)];
        for headroom in [79, 80, 289, 290] {
            let mut b = book(0, &lanes);
            b.insurance.budget.limit_atoms = 300 + headroom;
            let x = plan_capacity(&[b]).unwrap()[0];
            let both = exit != Some(2) && headroom == 290;
            let (draw, lots, debt) = if both {
                (290, 0, 0)
            } else if headroom < 80 {
                (0, 5, 290)
            } else {
                (80, 1, 210)
            };
            assert_eq!(
                (x.drawn_atoms, x.unassigned_lots, x.uncovered_units),
                (draw, lots, debt * SCALE)
            );
            assert_eq!(x.remaining_drawable_atoms, headroom - draw);
        }
    }
}
#[test]
fn adverse_funding_and_departure_have_no_credit_for_a_future_sale() {
    let lanes = [lane(0, 4, 6, 1500, Some(1)), lane(0, 5, 4, 1000, None)];
    let mut b = book(0, &lanes);
    b.losses[1].snapshot.index = -100 * SCALE;
    let x = plan_capacity(&[b]).unwrap()[0];
    assert_eq!(
        (x.drawn_atoms, x.unassigned_lots, x.uncovered_units),
        (0, 5, 390 * SCALE)
    );
    assert_eq!(x.assignments, [None, None]);
}
#[test]
fn headroom_is_gross_and_no_reordering_decides_the_winner() {
    let mut lanes = [lane(0, 5, 4, 1000, None), lane(0, 4, 6, 1500, None)];
    let base = plan_capacity(&[book(0, &lanes)]).unwrap();
    lanes.reverse();
    assert_eq!(plan_capacity(&[book(0, &lanes)]).unwrap(), base);
    let mut counted = 0;
    for liquidity in [79, 80, 289, 290, 500] {
        for drawn in 0..=600 {
            let mut b = book(0, &lanes);
            b.insurance.insurance_funded = liquidity;
            b.insurance.budget.drawn_atoms = drawn;
            let amount = liquidity.min(600 - drawn);
            let x = plan_capacity(&[b]).unwrap()[0];
            let expected = if amount >= 290 {
                290
            } else if amount >= 80 {
                80
            } else {
                0
            };
            assert_eq!(
                (x.drawn_atoms, x.remaining_drawable_atoms),
                (expected, amount - expected)
            );
            counted += 1;
        }
    }
    assert_eq!(counted, 3005);
    lanes[1].fraction = SCALE;
    assert_eq!(plan_capacity(&[book(0, &lanes)]), Err(Error::Bounds));
}
