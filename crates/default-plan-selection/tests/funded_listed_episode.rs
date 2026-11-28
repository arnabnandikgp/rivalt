//! Proposed default workload from the signed cash-access book. Only the shock is hypothetical.
#![cfg(feature = "indexed-settlement")]
use default_plan_selection::market_indexed::{verify_book, Cell, Member, RatesProof};

#[test]
fn btc_and_eth_creditors_share_the_cross_debt_after_a_sol_gain() {
    // One BTC long at 60,002, ten ETH shorts at 29,998 and ten SOL longs at 152.
    // Settlement indices 53,002 / 33,498 / 332 leave a 26-atom deficit.
    let funded = [
        1_000_000, 1_000_000, 1_000_000, 1_000_000, 1_000_000, 1_000_000, 40_174, 1_000_000, 0,
        100_000, 100_000, 100_000,
    ];
    let mut members = funded.map(|cash| Member {
        cash,
        cells: vec![Cell::default(); 3],
    });
    for (member, market, lots, claim) in [
        (0, 0, -1, 7_000),
        (3, 1, 10, 35_000),
        (6, 0, 1, -7_000),
        (6, 1, -10, -35_000),
        (6, 2, 10, 1_800),
        (9, 2, -10, -1_800),
    ] {
        members[member].cells[market] = Cell {
            claim,
            lots,
            eligible: claim.max(0) as u32,
        };
    }
    // Independent exact fractions from tests/financial/indexed_default_certificate.py.
    // Each line is the rate denominator and the BTC, ETH and SOL numerators.
    let proof = RatesProof {
        denominator: 0,
        selected: 13,
        numerators: vec![
            5250, 5249, 5249, 5250, 36744750, 36743000, 36737751, 36744750, 183744750, 183709751,
            183715000, 183744750, 734874003, 734839004, 734755020, 734874003, 91869750, 91852251,
            91857500, 91869750, 122475501, 122469668, 122459170, 122475501, 183734250, 183699253,
            183715000, 183734250, 734832009, 734797012, 734755020, 734832009, 45932250, 45923501,
            45928750, 45932250, 183702753, 183694004, 183688755, 183702753, 36744750, 36737751,
            36743000, 36744750, 20997, 20996, 20996, 20997, 91859250, 91841753, 91857500, 91859250,
            367384509, 367367012, 367377510, 367384509,
        ],
    };
    let result = verify_book(&members, &[0; 3], &[3, 15, 0], &proof, None).unwrap();
    assert_eq!(result.checked_plans, 14);
    assert_eq!(&result.spent[..3], &[3, 15, 0]);
    assert_eq!(&result.charges[..3], &[1, 6, 0]);
    assert_eq!(
        result.cash,
        [
            1_006_999, 1_000_000, 1_000_000, 1_034_993, 1_000_000, 1_000_000, 0, 1_000_000, 0,
            98_200, 100_000, 100_000
        ]
    );
    assert!(verify_book(
        &members,
        &[0; 3],
        &[3, 15, 0],
        &RatesProof {
            selected: 0,
            ..proof
        },
        None
    )
    .is_err());
}

#[test]
fn unframed_rates_must_encode_both_half_atom_debt_payments() {
    // Both cross debtors forward half an atom to each destination. The fourth
    // market has a real unpaid creditor so the terminal settlement is eligible.
    let accounts = [
        (1, [-1, -1, 1, 0]), (1, [-1, -1, 1, 0]), (0, [2, 2, 0, 0]),
        (2, [0, 0, -2, 0]), (0, [0, 0, 0, -1]), (0, [0, 0, 0, 1]),
    ];
    let members = accounts.map(|(cash, claims)| Member {
        cash,
        cells: claims.map(|claim| Cell { claim, ..Cell::default() }).to_vec(),
    });
    let proof = |unit| RatesProof { denominator: unit, selected: 0, numerators: vec![unit, unit, unit, 0] };
    assert!(verify_book(&members, &[0; 4], &[0; 4], &proof(1), None).is_err());
    let settlement = verify_book(&members, &[0; 4], &[0; 4], &proof(2), None).unwrap();
    assert_eq!(settlement.cash, [0, 0, 4, 0, 0, 0]);
}

#[test]
fn fractional_sol_proceeds_clip_insurance_and_preserve_the_original_debt_split() {
    use default_plan_selection::market_indexed::{verify_scaled_frozen_book, Episode};
    const SCALE: i64 = 1_000_000_000;
    // A separate exact-fraction calculation: the SOL maker pays floor(1819.99375)
    // = 1819. The trader forwards it in the original 1:5 BTC/ETH debt ratio.
    let members = || {
        [(1_000_000, [7000*SCALE, 0, 0], [-1,0,0]),
         (1_000_000, [0, 35000*SCALE, 0], [0,10,0]),
         (40_174, [-7000*SCALE, -35000*SCALE, 1820*SCALE-6_250_000], [1,-10,10]),
         (100_000, [0, 0, -(1820*SCALE-6_250_000)], [0,0,-10])]
        .map(|(cash, claims, lots)| Member { cash, cells: (0..3).map(|m| Cell {
            claim: claims[m], lots: lots[m], eligible: (claims[m].max(0)/SCALE) as u32,
        }).collect() }).into()
    };
    let verify = |words| verify_scaled_frozen_book(members(), &[0;3], &[3,15,0],
        &RatesProof {denominator:0, selected:0, numerators:words}, Episode {
            venue:&[4;32], ordinal:1, member_ids:&[0,3,6,9], market_ids:&[0,1,2], capacities:&[],
        });
    let frame = |totals: [u64;3], unit| {
        let mut result = vec![0,unit];
        for total in totals {
            result.extend([total as u32, (total>>32) as u32]);
        }
        result
    };
    // Use an exact multiple of the minimal 480 grid so high u32 words are used.
    let grid = 480 * 1000;
    let par = frame([7000,35000,1819].map(|atoms| atoms*u64::from(grid)), grid);
    let clipped = frame([3_359_920,16_799_600,873_120].map(|ticks| ticks*1000), grid);
    let correct = [par.clone(),clipped.clone()].concat();
    let result = verify(correct.clone()).unwrap();
    assert_eq!(result.cash, [1_007_000,1_034_999,0,98_181]);
    assert_eq!(&result.spent[..3], &[1,5,0]);
    assert_eq!(&result.charges[..3], &[0;3]);
    assert!(verify(clipped).is_err());
    assert!(verify(par).is_err());
    let mut changed = correct.clone();
    changed[2] -= 1;
    assert!(verify(changed).is_err());
    let mut changed_high_word = correct;
    changed_high_word[5] ^= 1;
    assert!(verify(changed_high_word).is_err());
}

#[test]
fn fractional_market_total_must_divide_exactly_between_its_creditors() {
    use default_plan_selection::market_indexed::{verify_scaled_frozen_book, Episode};
    // One atom collected against a debt of two. Claims of 0.5 and 1.5
    // receive exactly 0.25 and 0.75 before whole-atom wallet rounding.
    let verify = |grid| {
        let rows = [(1, -2_000_000_000), (0, 500_000_000), (0, 1_500_000_000)]
            .map(|(cash, claim)| Member {
                cash,
                cells: vec![Cell { claim, ..Cell::default() }],
            });
        verify_scaled_frozen_book(
            rows.into(),
            &[0],
            &[0],
            &RatesProof { denominator: 0, selected: 0, numerators: vec![0, grid, grid, 0] },
            Episode {
                venue: &[4; 32], ordinal: 1, member_ids: &[0, 1, 2],
                market_ids: &[0], capacities: &[],
            },
        )
    };
    assert_eq!(verify(4).unwrap().cash, [0, 0, 1]);
    // A half-atom grid fits the market total and both original claims, but
    // cannot represent either creditor's individual payment.
    assert!(verify(2).is_err());
}

#[test]
fn idle_collateral_is_independent_of_the_five_billion_payment_grid() {
    use default_plan_selection::market_indexed::{verify_scaled_frozen_book, Episode, Error};
    let settle = |idle_cash| {
        let rows = [
            (1, -5_000_000_000),
            (0, 1_000_000_001),
            (0, 3_999_999_999),
            (idle_cash, 0),
        ]
        .map(|(cash, claim)| Member {
            cash,
            cells: vec![Cell {
                claim,
                ..Cell::default()
            }],
        });
        verify_scaled_frozen_book(
            rows.into(),
            &[0],
            &[0],
            &RatesProof {
                denominator: 0,
                selected: 0,
                numerators: vec![0, 0, 705_032_704, 1, 705_032_704, 1],
            },
            Episode {
                venue: &[4; 32],
                ordinal: 1,
                member_ids: &[0, 1, 2, 3],
                market_ids: &[0],
                capacities: &[],
            },
        )
    };
    // All six atoms that enter the grid fit. The idle member's cash has no claim edge.
    for deposit in [3_689_348_808, 3_689_348_809, 5_000_000_000, clearing_accounting::MAX_CASH - 1] {
        assert_eq!(settle(deposit).unwrap().cash, [0, 0, 1, deposit]);
    }
    assert!(matches!(settle(clearing_accounting::MAX_CASH + 1), Err(Error::UnsupportedBook)));
}

#[test]
fn solvent_shorts_do_not_supply_forced_lots_to_an_insolvent_short() {
    use clearing_accounting::attribution::{FrozenCapacity, LotRate};
    use default_plan_selection::market_indexed::{verify_frozen_book, Episode};

    let members = [(0, -6, -1), (0, 8, 4), (2, -2, -3)].map(|(cash, claim, lots)| Member {
        cash,
        cells: vec![
            Cell { claim, lots, eligible: claim.max(0) as u32 },
            Cell::default(),
            Cell::default(),
        ],
    });
    let capacity = FrozenCapacity::from_frozen_rate(
        LotRate { numerator: 2, denominator: 1 }, 4, 8 * financial_core::SCALE,
    ).unwrap();
    let capacities = [(1, 0, capacity)];
    let episode = Episode { venue: &[1; 32], ordinal: 1, member_ids: &[0, 1, 2],
        market_ids: &[0, 1, 17], capacities: &capacities };
    // The solvent short pays two atoms. Of the long's four lots, just one
    // can close against the defaulting short. Rates for charges 0,1,2 are
    // 2/8, 2/7 and 2/6. The other three lots belong to the solvent short.
    let proof = RatesProof { denominator: 0, selected: 2,
        numerators: vec![4,1,4,4, 7,2,7,7, 3,1,3,3] };
    let verified = verify_frozen_book(&members, &[0;3], &[0;3], &proof, episode).unwrap();
    assert_eq!(verified.cash, [0,2,0]);
    assert_eq!(verified.charges[..3], [2,0,0]);
    assert_eq!(verified.checked_plans, 3);
    let wrong = RatesProof {selected: 3, ..proof.clone()};
    assert!(verify_frozen_book(&members, &[0;3], &[0;3], &wrong, episode).is_err());
    assert!(verify_frozen_book(&members,&[0;3],&[0;3],&proof,Episode{capacities:&[],..episode}).is_err());
}
