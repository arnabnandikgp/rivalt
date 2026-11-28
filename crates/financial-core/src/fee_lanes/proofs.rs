use super::*;

/// Two collections can land on different lanes. Only a new delta earns fees.
#[kani::proof]
#[kani::unwind(12)]
fn fee_batches_conserve_atoms() {
    let carry = kani::any::<u8>();
    kani::assume(carry < 4);
    let fees = [kani::any::<u16>(), kani::any::<u16>()];
    let opening = FeeCheckpoint {
        classified: u128::from(kani::any::<u64>()),
        carry,
    };
    let initial = MarketFunds {
        insurance: u64::from(kani::any::<u16>()),
        retained: u64::from(kani::any::<u16>()),
    };
    let mut lanes = [
        FeeLane {
            collected: opening.classified,
        },
        FeeLane::default(),
    ];
    lanes[0] = lanes[0].record(u64::from(fees[0])).unwrap();
    let first = classify(opening, initial, &lanes).unwrap();
    let second_lane = usize::from(kani::any::<bool>());
    lanes[second_lane] = lanes[second_lane].record(u64::from(fees[1])).unwrap();
    let split = classify(first.checkpoint, first.funds, &lanes).unwrap();
    let once = classify(opening, initial, &lanes).unwrap();
    let total = u64::from(fees[0]) + u64::from(fees[1]);
    let earned = (total + u64::from(carry)) / 4;
    assert_eq!(split.funds, once.funds);
    assert_eq!(split.checkpoint, once.checkpoint);
    assert_eq!(once.funds.insurance - initial.insurance, earned);
    assert_eq!(once.funds.retained - initial.retained, total - earned);
    assert_eq!(
        u64::from(split.checkpoint.carry),
        (total + u64::from(carry)) % 4
    );
    let replay = classify(split.checkpoint, split.funds, &lanes).unwrap();
    assert_eq!(replay.funds, split.funds);
    assert_eq!(replay.checkpoint, split.checkpoint);
    assert_eq!(replay.new_fees, 0);
    kani::cover!(second_lane == 1 && fees[0] == 13 && fees[1] == 13 && carry == 2 && earned == 7);
}
