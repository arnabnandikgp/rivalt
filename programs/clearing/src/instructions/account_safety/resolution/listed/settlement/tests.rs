use super::*;
use crate::test_support::TestAccount;
use std::{env, fs};

#[test]
#[ignore = "uses finalized account images from the funded claim-precision workload"]
fn read_finalized_claim_precision_accounts() {
    let venue = Address::from_str_const(&env::var("RIVALT_CLAIM_VENUE").unwrap());
    let index = env::var("RIVALT_CLAIM_FUNDING_INDEX")
        .unwrap()
        .parse::<i128>()
        .unwrap();
    assert!(index > 0 && index * 10 < math::SCALE);
    let mut count = 0;
    let mut fractional = 0;
    for file in fs::read_dir(env::var("RIVALT_CLAIM_ACCOUNT_DIR").unwrap()).unwrap() {
        let path = file.unwrap().path();
        let (address, expected) = path
            .file_name()
            .unwrap()
            .to_str()
            .unwrap()
            .split_once('.')
            .unwrap();
        let mut account = TestAccount::new(
            Address::from_str_const(address),
            crate::ID,
            &fs::read(&path).unwrap(),
            false,
            false,
        );
        let view = account.view();
        let values = |funding| {
            [(0, 60_000, 0), (1, 30_000, 0), (2, 150, funding)].map(
                |(market, reference, funding)| FrozenListedMarket {
                    market,
                    reference,
                    funding,
                    ..Default::default()
                },
            )
        };
        let load = |funding| {
            let mut members = FrozenMembers {
                bases: None,
                ids: vec![],
                rows: vec![],
                capacities: vec![],
                gross: [0; WIDTH],
                cash: 0,
            };
            members.read(&view, &venue, 12, &values(funding)).unwrap();
            members.rows[0].cells[2]
        };
        let original = load(0);
        let funded = load(index);
        assert_eq!(
            funded.claim as i128,
            i128::from(original.claim) - i128::from(original.lots) * index
        );
        let has_fraction = i128::from(funded.claim) % math::SCALE != 0;
        assert_eq!(expected, if has_fraction { "fractional" } else { "whole" });
        fractional += u32::from(has_fraction);
        count += 1;
    }
    assert_eq!((count, fractional), (12, 2));
}

#[test]
fn terminal_loss_in_a_new_market_clears_a_solvent_unrelated_btc_position() {
    // Two funded BTC traders mark exactly at entry. Only the fourth market has
    // a shortfall: its debtor owes six atoms and can pay two.
    let markets = [0, 1, 2, 258];
    let member_ids = [10, 11, 12, 13];
    let mut rows: Vec<_> = [500, 500, 2, 0]
        .map(|cash| Member {
            cash,
            cells: vec![Cell::default(); markets.len()],
        })
        .into();
    rows[0].cells[0].lots = 1;
    rows[1].cells[0].lots = -1;
    rows[2].cells[3].claim = -6 * math::SCALE as i64;
    rows[3].cells[3].claim = 6 * math::SCALE as i64;
    let settled = default_plan_selection::market_indexed::verify_scaled_frozen_book(
        rows,
        &[0; 4],
        &[0; 4],
        &RatesProof {
            denominator: 3,
            selected: 0,
            numerators: vec![3, 3, 3, 1],
        },
        Episode {
            venue: &[1; 32],
            ordinal: 1,
            member_ids: &member_ids,
            market_ids: &markets,
            capacities: &[],
        },
    )
    .unwrap();
    assert_eq!(settled.cash, [500, 500, 0, 2]);

    let mut root = MarginAccount {
        id: member_ids[0],
        schema_version: SCHEMA_VERSION,
        lifecycle: MEMBER_FINANCIAL,
        activation_generation: 1,
        delegate_epoch: 1,
        subaccount_index: 1,
        mode: MODE_ISOLATED,
        isolated_market_index: 0,
        role: ROLE_TRADER,
        cash: 500,
        ..Default::default()
    };
    root.positions[0].lots = 1;
    root.positions[0].virtual_scaled = -100 * math::SCALE;
    root.positions[0].generation = 1;
    account_trading::model(&root).unwrap();
    let mut bytes = vec![0; MARGIN_ALLOCATION];
    crate::wire::write_account(&root, &mut bytes[..MARGIN_PREFIX]).unwrap();
    bytes[MARGIN_PREFIX..MARGIN_PREFIX + 8].copy_from_slice(crate::profit_attribution::MAGIC);
    let mut backing = TestAccount::new(
        Address::new_from_array([42; 32]),
        crate::ID,
        &bytes,
        true,
        false,
    );
    let mut account = backing.view();
    let frozen = markets.map(|market| FrozenListedMarket {
        market,
        reference: 100,
        ..Default::default()
    });
    clear_root(&mut account, root.id, settled.cash[0], &frozen).unwrap();
    let after = MarginAccount::try_deserialize(&mut &account.try_borrow().unwrap()[..]).unwrap();
    assert_eq!(
        (
            after.cash,
            after.positions[0].lots,
            after.positions[0].generation
        ),
        (500, 0, 2)
    );
}
