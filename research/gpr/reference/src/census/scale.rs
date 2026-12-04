//! Host-only scale control for the complete, immutable, all-flat census.
//! Run explicitly with the release-profile command in the experimentation record.
use super::*;
use std::time::Instant;

#[test]
#[ignore = "explicit host measurement, not a signed clearing workload"]
fn fixed_exposure_flat_creditor_population() {
    const TOTAL_LOTS: usize = 100_000;
    const PRICE_CHANGE: usize = 250;
    const FUNDED: i64 = 20_000_000;
    for count in [100, 1_000, 10_000, 100_000] {
        let lots = TOTAL_LOTS / count;
        assert_eq!(lots * count, TOTAL_LOTS);
        let face = (lots * PRICE_CHANGE) as i64;
        let mut registry = Registry::new(1);
        let mut witnesses = Vec::with_capacity(count + 1);
        let setup = Instant::now();
        // All creditors closed the same matched price move. One debtor supplied
        // the funds before cutoff. Its exhausted row has zero eligible face.
        for i in 0..=count {
            let mut address = [0; 32];
            address[..8].copy_from_slice(&(i as u64).to_le_bytes());
            let origin = Origin::Isolated(address);
            registry
                .enroll(Row {
                    id: origin.clone(),
                    sequence: 1,
                    owner: format!("owner-{i}"),
                    capital: CapitalScope::Trader(address),
                    face: whole(if i == count { 0 } else { face }),
                    principal: whole(0),
                })
                .unwrap();
            witnesses.push(Some((origin, 1)));
        }
        let setup_us = setup.elapsed().as_micros();
        let scope = Scope {
            market: 1,
            generation: 1,
            registry_revision: registry.revision(),
            mark: 350,
            funding_epoch: 0,
            funding_index: 0,
            policy_revision: 1,
        };
        let scan = Instant::now();
        let mut cursor = registry.freeze(scope.clone()).unwrap();
        let pages = witnesses.chunks(16);
        let page_count = pages.len();
        for (page, rows) in pages.enumerate() {
            cursor.visit(&scope, page * 16, rows).unwrap();
        }
        let (faces, principal) = cursor.completed().unwrap();
        let scan_us = scan.elapsed().as_micros();
        assert_eq!(
            faces.values().sum::<Amount>(),
            whole((TOTAL_LOTS * PRICE_CHANGE) as i64)
        );
        assert_eq!(principal, &whole(0));
        let distribute = Instant::now();
        let awards = cursor.distribute(whole(FUNDED)).unwrap();
        let distribution_us = distribute.elapsed().as_micros();
        // Independently price each settled lot: 250 face, 200 funded and 50 impaired.
        assert_eq!(awards.reserve_remaining, whole(FUNDED));
        assert_eq!(awards.dust, whole(0));
        for (owner, award) in &awards.owners {
            let expected = if owner == &format!("owner-{count}") {
                0
            } else {
                lots as i64 * 200
            };
            assert_eq!(award.local.values().sum::<Amount>(), whole(expected));
            assert_eq!(award.joint, whole(0));
        }
        println!("flat-census,{count},{page_count},{setup_us},{scan_us},{distribution_us}");
    }
}
