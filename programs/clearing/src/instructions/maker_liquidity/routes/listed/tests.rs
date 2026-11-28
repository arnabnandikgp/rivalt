use super::*;
use crate::instructions::account_cash::tests::fixture_snapshot;
use clearing_accounting::{market_slots::MarketSlots, Mode};
use financial_core::{margin::Risk, SCALE};

fn account(id: u64, cash: u64, market: Option<u16>) -> ListedMargin {
    let maker = market.is_some();
    let mut root = Box::new(MarginAccount {
        id,
        cash,
        schema_version: SCHEMA_VERSION,
        lifecycle: MEMBER_FINANCIAL,
        activation_generation: 1,
        subaccount_index: u32::from(maker),
        mode: if maker { MODE_ISOLATED } else { MODE_CROSS },
        isolated_market_index: if maker {
            LISTED_CAPITAL_TAG
        } else {
            CROSS_MARKET_SENTINEL
        },
        role: if maker { ROLE_MAKER } else { ROLE_TRADER },
        owner: Address::new_from_array([id as u8; 32]),
        delegate_epoch: 1,
        ..Default::default()
    });
    if !maker {
        // Two longs opened at 100, current mark 100, so 20 atoms of existing IM.
        for position in &mut root.positions {
            position.lots = 1;
            position.virtual_scaled = -100 * SCALE;
            position.generation = 1;
        }
    }
    let mode = market.map_or(Mode::Cross, |id| Mode::Isolated(id.into()));
    ListedMargin {
        root,
        directory: MarketSlots::new(mode, if maker { 1 } else { 6 }),
    }
}

#[test]
fn two_funded_makers_share_one_fee_and_only_filled_roots_advance() {
    let snapshot = fixture_snapshot();
    let market = u16::MAX;
    let trader = account(1, 177, None);
    let makers = [
        account(2, 75, Some(market)),
        account(3, 75, Some(market)),
        account(4, 0, Some(market)),
    ];
    let source = MarketWindow {
        market,
        current: Risk {
            lower: 150,
            upper: 150,
            funding: 0,
        },
        funding_low: 0,
        funding_high: 0,
    };
    let mut book = Book {
        liquidation: None,
        trader: &trader,
        makers: &makers,
        base: &snapshot,
        trader_windows: core::slice::from_ref(&source),
        selected: &source,
        gross_lots: 0,
    };
    // Two five-lot legs at aggregate gross 1,506: 150 new IM + 6 debt + 20 old IM + 1 fee.
    let allocation = routing::Allocation {
        lots: [5, 5, 0],
        amounts: [751, 755, 0],
        gross: 1506,
        fee: 1,
        all_in: 1507,
    };
    let selected = book.candidate(0, &allocation).unwrap();
    assert_eq!(selected.gross_lots, 20);
    assert_eq!(
        (
            selected.trader.root.cash,
            selected.trader.root.nonce,
            selected.trader.root.state_version
        ),
        (176, 1, 1)
    );
    assert_eq!(
        selected.trader.participant(market).unwrap().virtual_scaled,
        -1506 * SCALE
    );
    assert_eq!(selected.makers.len(), 2);
    for (index, maker) in selected.makers {
        assert_eq!(
            (maker.root.cash, maker.root.nonce, maker.root.state_version),
            (75, 0, 1)
        );
        assert_eq!(maker.participant(market).unwrap().lots, -5);
        assert_eq!(
            maker.participant(market).unwrap().virtual_scaled,
            i128::from(allocation.amounts[index]) * SCALE
        );
    }
    // A selected underfunded maker or an exhausted gross-lots cap refuses the whole candidate.
    let underfunded = [
        account(2, 74, Some(market)),
        account(3, 75, Some(market)),
        account(4, 0, Some(market)),
    ];
    book.makers = &underfunded;
    assert!(book.candidate(0, &allocation).is_err());
    book.makers = &makers;
    book.gross_lots = financial_core::MAX_GROSS_LOTS - 19;
    assert!(book.candidate(0, &allocation).is_err());
    assert!(trader.directory.records().is_empty());
    assert!(makers
        .iter()
        .all(|maker| maker.directory.records().is_empty()));
}

#[test]
fn listed_maker_liquidation_checks_the_complete_margin_after_the_fee() {
    let snapshot = fixture_snapshot();
    let market = 17;
    let window = MarketWindow {
        market,
        current: Risk {
            lower: 1500,
            upper: 1500,
            funding: 0,
        },
        funding_low: 0,
        funding_high: 0,
    };
    let sources = [window];
    let mut trader = account(1, 2000, None);
    let makers = [
        account(2, 2000, Some(market)),
        account(3, 2000, Some(market)),
        account(4, 2000, Some(market)),
    ];
    let (bought, _, _) = route::candidate(
        trader.participant(market).unwrap(),
        &[makers[0].participant(market).unwrap()],
        &[(10, 15020)],
        0,
        0,
        0,
    )
    .unwrap();
    trader
        .admit_fill(&snapshot, market, bought, 15020, &sources)
        .unwrap();
    trader.root.cash = 773;
    // Ten listed lots lose 20 at the adverse price. MM = 750 listed + 5 BTC + 5 ETH.
    let before = trader.maintenance(&snapshot, &sources).unwrap();
    assert_eq!((before.equity, before.deficit), (753 * SCALE, 7 * SCALE));
    let book = Book {
        trader: &trader,
        makers: &makers,
        base: &snapshot,
        trader_windows: &sources,
        selected: &window,
        gross_lots: 20,
        liquidation: Some(before),
    };
    let ask = |lots, gross| routing::Allocation {
        lots: [lots, 0, 0],
        amounts: [gross, 0, 0],
        gross,
        fee: 1,
        all_in: gross - 1,
    };
    assert!(book.candidate(1, &ask(1, 1499)).is_err()); // outside the adverse bound
    assert!(book.candidate(1, &ask(1, 1500)).is_err()); // fee reduces equity
    assert!(book.candidate(1, &ask(2, 3004)).is_err()); // bulk closes past recovery
    let filled = book.candidate(1, &ask(1, 1502)).unwrap();
    let after = filled.trader.maintenance(&snapshot, &sources).unwrap();
    assert_eq!((after.equity, after.deficit), (754 * SCALE, 0));
    assert_eq!(filled.trader.participant(market).unwrap().lots, 9);
    assert_eq!(filled.trader.root.cash, 772);
    assert_eq!(trader.participant(market).unwrap().lots, 10);
}

#[test]
fn a_one_lot_forced_close_can_restore_maintenance_below_the_ordinary_minimum() {
    let snapshot = fixture_snapshot();
    let market = 17;
    let source = MarketWindow {
        market,
        current: Risk {
            lower: 150,
            upper: 150,
            funding: 0,
        },
        funding_low: 0,
        funding_high: 0,
    };
    let mut trader = account(1, 500, None);
    let maker = account(2, 500, Some(market));
    let start = trader.participant(market).unwrap();
    let (opened, _, _) = route::candidate(
        start,
        &[maker.participant(market).unwrap()],
        &[(10, 1520)],
        0,
        0,
        0,
    )
    .unwrap();
    trader
        .admit_fill(&snapshot, market, opened, 1520, &[source])
        .unwrap();
    let (seven, _, _) = route::candidate(
        opened,
        &[maker.participant(market).unwrap()],
        &[(7, 1064)],
        1,
        0,
        0,
    )
    .unwrap();
    trader
        .admit_fill(&snapshot, market, seven, 1064, &[source])
        .unwrap();
    trader.root.cash = 34;
    // Three remaining longs lose 6. Equity is 28, and MM is 10 + ceil(450/20) = 33.
    // At a 152 bid, one lot at a one-atom fee would leave equity 29 and MM 25.
    let health = trader.maintenance(&snapshot, &[source]).unwrap();
    assert_eq!((health.equity, health.deficit), (28 * SCALE, 5 * SCALE));
    let rest = trader.participant(market).unwrap();
    for lots in 1..=3 {
        assert!(matches!(
            route::candidate(
                rest,
                &[maker.participant(market).unwrap()],
                &[(lots, lots * 152)],
                1,
                0,
                0
            ),
            Err(financial_core::Error::Bounds)
        ));
    }
    let makers = [
        maker,
        account(3, 500, Some(market)),
        account(4, 500, Some(market)),
    ];
    let sources = [source];
    let book = Book {
        trader: &trader,
        makers: &makers,
        base: &snapshot,
        trader_windows: &sources,
        selected: &source,
        gross_lots: 6,
        liquidation: Some(health),
    };
    let sale = |lots| routing::Allocation {
        lots: [lots, 0, 0],
        amounts: [lots * 152, 0, 0],
        gross: lots * 152,
        fee: 1,
        all_in: lots * 152 - 1,
    };
    assert!(book.candidate(1, &sale(2)).is_err());
    let paid = book.candidate(1, &sale(1)).unwrap().trader;
    let after = paid.maintenance(&snapshot, &sources).unwrap();
    assert_eq!(
        (paid.root.cash, after.equity, after.deficit),
        (33, 29 * SCALE, 0)
    );
}
