use rivalt_v03_core::obligations::{observe, Contribution, Layout, Shard, SlotState};
use rivalt_v03_core::{Error, Position, SCALE};

const LAYOUT: Layout = Layout {
    market: 9,
    shards: 2,
};
const NONE: Contribution = Contribution::EMPTY;

fn change(units: i128) -> Contribution {
    Contribution::slot(SlotState {
        position: Position {
            trading: units,
            ..Position::default()
        },
        ..SlotState::default()
    })
    .unwrap()
}

#[test]
fn only_an_exact_layout_can_be_observed() {
    let first = Shard::empty(LAYOUT, 0).unwrap();
    let last = Shard::empty(LAYOUT, 1).unwrap();
    let foreign = Shard::empty(
        Layout {
            market: 8,
            ..LAYOUT
        },
        0,
    )
    .unwrap();
    let wrong_width = Shard::empty(
        Layout {
            shards: 1,
            ..LAYOUT
        },
        0,
    )
    .unwrap();
    for input in [
        [last, first],
        [first, first],
        [foreign, last],
        [wrong_width, last],
    ] {
        assert_eq!(observe(LAYOUT, &input), Err(Error::IncompletePortfolio));
    }
    assert!(observe(LAYOUT, &[first]).is_err());
    assert!(observe(LAYOUT, &[first, last, last]).is_err());
    for shards in [0, 3, 33, 64] {
        assert!(Shard::empty(Layout { shards, ..LAYOUT }, 0).is_err());
    }
    assert!(Shard::empty(LAYOUT, 2).is_err());
}

#[test]
fn exact_credit_and_debt_survive_churn_and_stale_updates() {
    let [a, b] = [0, 1].map(|i| Shard::empty(LAYOUT, i).unwrap());
    let winner = change(50 * SCALE);
    let debtor = change(-20 * SCALE);
    assert_eq!(a.replace(0, winner, NONE), Err(Error::Arithmetic));
    let a = a.replace(0, NONE, winner).unwrap();
    let a = a.replace(1, NONE, winner).unwrap();
    let b = b.replace(0, NONE, debtor).unwrap();
    let t = observe(LAYOUT, &[a, b]).unwrap();
    assert_eq!(
        (t.credit_units, t.debt_units, t.flat_credit()),
        (100 * SCALE as u128, 20 * SCALE as u128, None)
    );
    assert_eq!(b.replace(0, debtor, NONE), Err(Error::Restricted));
    let b = b.replace(1, debtor, Contribution::RECEIPT).unwrap();
    assert!(observe(LAYOUT, &[a, b]).unwrap().flat_credit().is_none());
    let b = b.replace(2, Contribution::RECEIPT, NONE).unwrap();
    assert_eq!(
        observe(LAYOUT, &[a, b]).unwrap().flat_credit(),
        Some(100 * SCALE as u128)
    );
    let a = a.replace(2, winner, NONE).unwrap();
    let a = a.replace(3, winner, NONE).unwrap();
    assert_eq!(observe(LAYOUT, &[a, b]).unwrap().flat_credit(), Some(0));
    assert_eq!(a.replace(4, NONE, NONE).unwrap(), a);
}

#[test]
fn zero_reservation_does_not_imply_that_orders_are_gone() {
    let empty = SlotState::default();
    let [a, b] = [0, 1].map(|i| Shard::empty(LAYOUT, i).unwrap());
    for state in [
        SlotState { orders: 1, ..empty },
        SlotState {
            reserved_atoms: 1,
            ..empty
        },
        SlotState {
            funded_fraction: 1,
            ..empty
        },
        SlotState {
            cross: true,
            position: Position {
                funding: SCALE,
                ..Position::default()
            },
            ..empty
        },
        SlotState {
            position: Position {
                funding: 1,
                ..Position::default()
            },
            ..empty
        },
    ] {
        let blocker = Contribution::slot(state).unwrap();
        let next = a.replace(0, NONE, blocker).unwrap();
        assert_eq!(observe(LAYOUT, &[next, b]).unwrap().flat_credit(), None);
    }
    assert!(Contribution::slot(SlotState {
        funded_fraction: SCALE,
        ..empty
    })
    .is_err());
    assert!(Contribution::slot(SlotState {
        reserved_atoms: -1,
        ..empty
    })
    .is_err());
    assert!(Contribution::slot(SlotState {
        position: Position {
            checkpoint: 1,
            ..Position::default()
        },
        ..empty
    })
    .is_err());
}
