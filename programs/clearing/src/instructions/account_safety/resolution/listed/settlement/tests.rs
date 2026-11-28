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
