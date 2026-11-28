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
            members.read(&view, &venue, 12, &values(funding))
        };
        // The same address, owner, directory and entry bytes pass the integer control.
        load(0).unwrap();
        match expected {
            "whole" => load(index).unwrap(),
            "fractional" => {
                assert_eq!(load(index).unwrap_err(), ClearingError::Resolution.into());
                fractional += 1;
            }
            _ => panic!("unexpected account-image suffix"),
        }
        count += 1;
    }
    assert_eq!((count, fractional), (12, 2));
}
