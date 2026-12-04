use super::*;
use serde::Deserialize;
use std::process::Command;

#[derive(Deserialize)]
struct Input {
    vault: i64,
    surplus: i64,
    cash: Owners<i64>,
    markets: BTreeMap<u16, MarketInput>,
}

#[derive(Deserialize)]
struct MarketInput {
    mark: i64,
    mm_bps: u16,
    funding_index: i64,
    pool: i64,
    evidence: BTreeSet<String>,
    journal: Vec<Adjustment>,
    legs: Owners<LegInput>,
}

#[derive(Deserialize)]
struct Adjustment {
    reason: String,
    amount: i64,
}

#[derive(Deserialize)]
struct LegInput {
    lots: i64,
    open: i64,
    realized: i64,
    funding: i64,
    isolated: bool,
}

impl Input {
    fn state(self) -> Snapshot {
        Snapshot {
            vault: whole(self.vault),
            surplus: whole(self.surplus),
            cash: self.cash.into_iter().map(|(k, v)| (k, whole(v))).collect(),
            markets: self
                .markets
                .into_iter()
                .map(|(mid, m)| {
                    (
                        mid,
                        Market {
                            mark: whole(m.mark),
                            maintenance_bps: m.mm_bps,
                            funding_index: whole(m.funding_index),
                            available: whole(m.pool),
                            verified_debtors: m.evidence,
                            prior_adjustments: m
                                .journal
                                .into_iter()
                                .map(|j| match j.reason.as_str() {
                                    "external_recovery" | "insurance_draw" | "claim_impairment" => {
                                        whole(j.amount)
                                    }
                                    "insurance_refund" | "debt_writeoff" => whole(-j.amount),
                                    reason => panic!("unknown journal source {reason}"),
                                })
                                .collect(),
                            legs: m
                                .legs
                                .into_iter()
                                .map(|(name, l)| {
                                    (
                                        name,
                                        Leg {
                                            lots: l.lots,
                                            isolated: l.isolated,
                                            open: whole(l.open),
                                            realized: whole(l.realized),
                                            funding: whole(l.funding),
                                        },
                                    )
                                })
                                .collect(),
                        },
                    )
                })
                .collect(),
        }
    }
}

fn atom(n: i64) -> Amount {
    whole(n) * whole(1_000_000)
}

fn input(name: &str) -> Snapshot {
    let mut cases: Owners<Input> = serde_json::from_str(include_str!("../fixtures.json")).unwrap();
    cases.remove(name).unwrap().state()
}

fn book(name: &str) -> Book {
    Book::from_snapshot(input(name), 1).unwrap()
}

fn settle(w: &mut Book) {
    w.apply(Step::Collect("debtor")).unwrap();
    w.apply(Step::WriteOff("debtor")).unwrap();
    w.apply(Step::Seal).unwrap();
}

fn reject(w: &mut Book, action: Step<'_>) {
    let old = w.clone();
    assert!(w.apply(action).is_err());
    assert_eq!(
        old, *w,
        "rejection must preserve all rights, backing and journal"
    );
}

fn redeem(w: &mut Book, owner: &str, face: Amount) {
    w.apply(Step::Redeem {
        owner,
        signer: owner,
        face,
    })
    .unwrap();
}

#[test]
fn matched_counterparty_changes_when_the_same_award_can_be_paid() {
    for (name, payable) in [("paired_alice", true), ("paired_bob", false)] {
        let mut w = book(name);
        w.apply(Step::WriteOff("debtor")).unwrap();
        w.apply(Step::Seal).unwrap();
        let terms = w.terms().unwrap();
        assert_eq!(terms.gross, atom(2));
        assert_eq!(terms.initial_reserve, atom(1));
        assert_eq!(w.historical("alice"), atom(1));
        assert_eq!(w.cash("alice"), Some(&atom(40)));
        assert_eq!(w.cash("bob"), Some(&atom(40)));
        if payable {
            redeem(&mut w, "alice", atom(2));
            assert_eq!(w.cash("alice"), Some(&atom(41)));
        } else {
            reject(
                &mut w,
                Step::Redeem {
                    owner: "alice",
                    signer: "alice",
                    face: atom(2),
                },
            );
            assert_eq!(w.terms().unwrap().remaining, atom(1));
        }
    }
}

#[test]
fn equal_flat_claims_paid_in_both_orders() {
    for names in [["alice", "bob"], ["bob", "alice"]] {
        let mut w = book("flat");
        reject(&mut w, Step::WriteOff("debtor"));
        reject(&mut w, Step::Seal);
        settle(&mut w);
        let seal = w.terms().unwrap();
        assert_eq!(
            (
                seal.gross.clone(),
                seal.initial_reserve.clone(),
                seal.ratio.clone()
            ),
            (atom(100), atom(80), whole(4) / whole(5))
        );
        reject(&mut w, Step::Collect("debtor"));
        reject(&mut w, Step::Seal);
        reject(
            &mut w,
            Step::Redeem {
                owner: names[0],
                signer: "keeper",
                face: atom(50),
            },
        );
        for (i, owner) in names.into_iter().enumerate() {
            let starting = w.cash(owner).unwrap().clone();
            redeem(&mut w, owner, atom(1) / whole(7));
            redeem(&mut w, owner, atom(50) - atom(1) / whole(7));
            assert_eq!(w.cash(owner).unwrap(), &(starting + atom(40)));
            assert_eq!(
                w.terms().unwrap().remaining,
                if i == 0 { atom(40) } else { Amount::zero() }
            );
            reject(
                &mut w,
                Step::Redeem {
                    owner,
                    signer: owner,
                    face: atom(1),
                },
            );
        }
    }
}

#[test]
fn funding_is_collected_before_open_and_flat_gains_are_impaired() {
    let mut w = book("funding");
    assert_eq!(w.market().available, atom(90));
    w.apply(Step::WriteOff("debtor")).unwrap();
    reject(&mut w, Step::Seal);
    w.apply(Step::Collect("alice")).unwrap();
    assert_eq!(w.cash("alice").unwrap(), &Amount::zero());
    assert_eq!(w.market().available, atom(110));
    w.apply(Step::Seal).unwrap();
    assert_eq!(w.terms().unwrap().gross, atom(200));
    assert_eq!(w.historical("alice"), atom(55));
    assert_eq!(w.historical("bob"), atom(55));
    reject(
        &mut w,
        Step::Redeem {
            owner: "alice",
            signer: "alice",
            face: atom(1),
        },
    );
    redeem(&mut w, "bob", atom(100));
    assert_eq!(w.terms().unwrap().remaining, atom(55));
    reject(
        &mut w,
        Step::CloseAtCutoff {
            long: "alice",
            short: "bob",
            lots: 1,
        },
    );
    w.apply(Step::CloseAtCutoff {
        long: "alice",
        short: "short",
        lots: 1,
    })
    .unwrap();
    redeem(&mut w, "alice", atom(100));
    assert_eq!(w.cash("alice").unwrap(), &atom(55));
}

#[test]
fn receipts_preserve_principal_and_pay_profit_once() {
    let mut w = book("receipt");
    for who in ["winner", "debtor"] {
        w.apply(Step::ConvertFlatReceipt(who)).unwrap();
    }
    assert_eq!(w.principal["winner"], atom(100));
    assert_eq!(w.principal["debtor"], Amount::zero());
    assert_eq!(w.market().available, atom(100));
    reject(&mut w, Step::ConvertFlatReceipt("winner"));
    settle(&mut w);
    assert_eq!(w.terms().unwrap().gross, atom(120));
    assert_eq!(w.terms().unwrap().initial_reserve, atom(100));
    assert_eq!(w.cash("winner").unwrap(), &Amount::zero());
    reject(
        &mut w,
        Step::FundPrincipal {
            owner: "winner",
            signer: "debtor",
        },
    );
    w.apply(Step::FundPrincipal {
        owner: "winner",
        signer: "winner",
    })
    .unwrap();
    reject(
        &mut w,
        Step::FundPrincipal {
            owner: "winner",
            signer: "winner",
        },
    );
    redeem(&mut w, "winner", atom(120));
    assert_eq!(w.cash("winner").unwrap(), &atom(200));
    assert_eq!(w.terms().unwrap().remaining, Amount::zero());
}

#[test]
fn finalized_flat_eth_impairment_changes_btc_portfolio_health() {
    let mut w = book("cross");
    assert_eq!(w.health("alice").unwrap(), atom(5));
    let other_market = w.state.markets[&0].clone();
    let btc_only_health = w.health("btc-maker").unwrap();
    settle(&mut w);
    assert_eq!(w.health("alice").unwrap(), atom(-5));
    assert_eq!(w.health("btc-maker").unwrap(), btc_only_health);
    assert_eq!(w.state.markets[&0], other_market);
    reject(
        &mut w,
        Step::Redeem {
            owner: "alice",
            signer: "alice",
            face: atom(50),
        },
    );
}

#[test]
fn excess_and_funded_pre_gate_cash_stay_outside_the_ratio() {
    let mut funded = book("covered");
    settle(&mut funded);
    assert_eq!(funded.terms().unwrap().ratio, Amount::one());
    assert_eq!(funded.market().available, atom(90));
    let mut prepaid = book("prepaid");
    let alice = prepaid.cash("alice").cloned();
    prepaid.apply(Step::Collect("debtor")).unwrap();
    reject(&mut prepaid, Step::WriteOff("debtor"));
    reject(&mut prepaid, Step::Seal);
    assert!(prepaid.terms().is_none());
    assert_eq!(prepaid.market().legs["debtor"].signed(), atom(-20));
    assert_eq!(prepaid.market().available, atom(80));
    assert_eq!(prepaid.cash("alice").cloned(), alice);
    reject(
        &mut prepaid,
        Step::Redeem {
            owner: "alice",
            signer: "alice",
            face: atom(1),
        },
    );
}

#[test]
fn three_laws_reject_independent_corruptions_and_empty_pool_is_insufficient() {
    let original = input("funding");
    let mut bad = original.clone();
    bad.vault += atom(1);
    assert_eq!(Book::from_snapshot(bad, 1).unwrap_err(), "funded custody");
    let mut bad = original.clone();
    bad.markets
        .get_mut(&1)
        .unwrap()
        .legs
        .get_mut("alice")
        .unwrap()
        .lots = 2;
    assert_eq!(Book::from_snapshot(bad, 1).unwrap_err(), "signed exposure");
    let mut bad = original.clone();
    bad.markets.get_mut(&1).unwrap().legs.remove("bob");
    assert_eq!(Book::from_snapshot(bad, 1).unwrap_err(), "signed claims");
    let mut bad = input("flat");
    bad.markets.get_mut(&1).unwrap().verified_debtors.clear();
    assert_eq!(
        Book::from_snapshot(bad, 1).unwrap_err(),
        "verified default required"
    );
}

#[derive(Deserialize)]
struct Comparison {
    snapshot: Input,
    payouts: Vec<String>,
}

#[test]
fn differential_matched_trades_and_split_redemptions() {
    let result = Command::new("python3")
        .args(["-B", "differential.py"])
        .current_dir(env!("CARGO_MANIFEST_DIR"))
        .output()
        .unwrap();
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    let cases: Vec<Comparison> = serde_json::from_slice(&result.stdout).unwrap();
    assert_eq!(cases.len(), 64);
    for (n, case) in cases.into_iter().enumerate() {
        let mut w = Book::from_snapshot(case.snapshot.state(), 1).unwrap();
        settle(&mut w);
        let mut expected = case.payouts.into_iter().enumerate().collect::<Vec<_>>();
        let count = expected.len();
        expected.rotate_left(n % count);
        if n % 2 == 0 {
            expected.reverse();
        }
        for (i, payout) in expected {
            let who = format!("c{i}");
            let original = w.cash(&who).unwrap().clone();
            let face = w.terms().unwrap().rights[&who].face();
            let partial = &face / whole(13);
            redeem(&mut w, &who, partial.clone());
            redeem(&mut w, &who, face - partial);
            assert_eq!(
                w.cash(&who).unwrap() - original,
                payout.parse::<Amount>().unwrap()
            );
        }
        assert!(w.terms().unwrap().remaining.is_zero());
    }
}

#[test]
fn complete_impairment_does_not_claw_back_earlier_payment() {
    let mut w = book("empty_reserve");
    assert_eq!(w.cash("early"), Some(&atom(40)));
    settle(&mut w);
    let s = w.terms().unwrap();
    assert_eq!(s.gross, atom(50));
    assert!(s.ratio.is_zero() && s.initial_reserve.is_zero());
    redeem(&mut w, "later", atom(50));
    assert_eq!(w.cash("early"), Some(&atom(40)));
    assert_eq!(w.cash("later"), Some(&atom(20)));
    reject(
        &mut w,
        Step::Redeem {
            owner: "later",
            signer: "later",
            face: atom(1),
        },
    );
}

#[test]
fn bounded_exact_ratio_and_partition_properties() {
    // Enumerate all integer funding and face pairs through twelve and every
    // two-part partition of each claimant's face at this precision.
    for gross in 1..=12 {
        for available in 0..=gross + 2 {
            // The borrower loses gross. External recovery supplies any excess
            // over collected capital. The independent journal is the transfer.
            let mut state = input("flat");
            state.cash.insert("debtor".into(), Amount::zero());
            state.vault = state.cash.values().sum::<Amount>() + whole(available);
            let m = state.markets.get_mut(&1).unwrap();
            m.available = whole(available);
            m.prior_adjustments = if available == 0 {
                vec![]
            } else {
                vec![whole(available)]
            };
            m.legs.get_mut("debtor").unwrap().realized = whole(-gross);
            m.legs.get_mut("alice").unwrap().realized = whole(gross);
            m.legs.get_mut("bob").unwrap().realized = Amount::zero();
            let mut book = Book::from_snapshot(state, 1).unwrap();
            settle(&mut book);
            for first in 0..=gross {
                let mut w = book.clone();
                let before = w.cash("alice").unwrap().clone();
                for chunk in [first, gross - first] {
                    if chunk > 0 {
                        redeem(&mut w, "alice", whole(chunk));
                    }
                }
                assert_eq!(
                    w.cash("alice").unwrap() - before,
                    whole(gross.min(available))
                );
                assert!(w.terms().unwrap().remaining.is_zero());
                assert_eq!(w.market().available, whole((available - gross).max(0)));
            }
        }
    }
}

#[test]
fn unpaid_funding_offsets_only_the_owners_historical_gain_before_haircut() {
    let mut w = book("unpaid_funding");
    assert_eq!(w.cash("alice"), Some(&Amount::zero()));
    assert_eq!(w.market().legs["alice"].open, atom(100));
    assert_eq!(w.market().legs["alice"].funding, atom(-20));
    assert_eq!(w.market().available, atom(90));
    w.apply(Step::WriteOff("debtor")).unwrap();
    w.apply(Step::Seal).unwrap();
    let seal = w.terms().unwrap();
    assert_eq!(seal.gross, atom(180));
    assert_eq!(seal.initial_reserve, atom(90));
    assert_eq!(seal.ratio, whole(1) / whole(2));
    assert_eq!(w.historical("alice"), atom(40));
    assert_eq!(w.historical("bob"), atom(50));
    assert!(w.market().legs["alice"].funding.is_zero());
    assert_eq!(seal.rights["alice"].open_face, atom(80));
    reject(
        &mut w,
        Step::Redeem {
            owner: "alice",
            signer: "alice",
            face: atom(1),
        },
    );
    redeem(&mut w, "bob", atom(100));
    w.apply(Step::CloseAtCutoff {
        long: "alice",
        short: "short",
        lots: 1,
    })
    .unwrap();
    redeem(&mut w, "alice", atom(80));
    assert_eq!(w.cash("alice"), Some(&atom(40)));
}

#[test]
fn checked_product_matches_exact_ledger_or_rejects_overflow() {
    for (available, gross, face) in [
        (1, 3, 1),
        (80, 100, 50),
        (u64::MAX.into(), u64::MAX.into(), u64::MAX.into()),
    ] {
        let t = bounded::Terms::new(available, gross);
        let (units, rem) = t.entitlement(face).unwrap();
        let exact = Amount::new(
            num_bigint::BigInt::from(face) * num_bigint::BigInt::from(available),
            gross.into(),
        );
        assert_eq!(
            Amount::from_integer(units.into()) + Amount::new(rem.into(), gross.into()),
            exact
        );
    }
    let t = bounded::Terms::new(u128::MAX, u128::MAX);
    assert_eq!(t.entitlement(u128::MAX), None);
}

// A small-unit journal fixture. The one physical source transfer in "flat"
// is replaced by a fully identified external reserve transfer. Market input
// legs represent the same matched obligations as the quoted cutoff examples.
fn unit_book(faces: &[i64], available: i64, unit: &Amount) -> Book {
    let mut state = input("flat");
    let gross: i64 = faces.iter().sum();
    let m = state.markets.get_mut(&1).unwrap();
    m.legs.retain(|id, _| id == "debtor");
    m.legs.get_mut("debtor").unwrap().realized = -whole(gross) * unit;
    state.cash.insert("debtor".into(), Amount::zero());
    for (i, face) in faces.iter().enumerate() {
        let owner = format!("owner-{i}");
        state.cash.insert(owner.clone(), Amount::zero());
        m.legs.insert(
            owner,
            Leg {
                lots: 0,
                realized: whole(*face) * unit,
                funding: Amount::zero(),
                open: Amount::zero(),
                isolated: true,
            },
        );
    }
    m.available = whole(available) * unit;
    m.prior_adjustments = vec![m.available.clone()];
    state.vault = state.cash.values().sum::<Amount>() + &m.available;
    Book::with_precision(state, 1, Precision::InternalUnit(unit.clone())).unwrap()
}

#[test]
fn market_dust_is_booked_once_after_all_owners_at_internal_precision() {
    // 10^-6 fixture subatoms = 10^-12 quote atoms on the fine-index release.
    let unit = whole(1) / whole(1_000_000);
    let mut w = unit_book(&[1, 1, 1], 1, &unit);
    reject(&mut w, Step::Seal);
    assert!(w.market_dust().is_zero());
    settle(&mut w);
    assert_eq!(w.market_dust(), &unit);
    assert!(w.terms().unwrap().remaining.is_zero());
    for i in [2, 0, 1] {
        redeem(&mut w, &format!("owner-{i}"), unit.clone());
    }
    assert_eq!(w.market_dust(), &unit);
    reject(&mut w, Step::Seal);

    // Same owner's two categories have a combined 1.2-unit entitlement.
    let mut w = unit_book(&[2, 1, 2], 3, &unit);
    let leg = w.market_mut().legs.get_mut("owner-0").unwrap();
    leg.realized = unit.clone();
    leg.funding = unit.clone();
    w.audit().unwrap();
    settle(&mut w);
    assert_eq!(w.market_dust(), &unit);
    assert_eq!(w.terms().unwrap().remaining, &unit * whole(2));
    redeem(&mut w, "owner-0", unit.clone());
    assert_eq!(w.cash("owner-0"), Some(&Amount::zero()));
    redeem(&mut w, "owner-0", unit.clone());
    assert_eq!(w.cash("owner-0"), Some(&unit));
    assert_eq!(w.market_dust(), &unit);
    // This single internal unit is funded even though it cannot leave SPL
    // custody on its own.
}

#[test]
fn same_owner_isolated_funding_debt_does_not_reduce_a_sibling_face() {
    use census::{CapitalScope, IsolatedBinding, Origin, Registry, Scope};
    // Keys in the economic ledger identify separate isolated obligations.
    // Wallet identity enters the independent census only after debt resolution.
    let flat = |realized, funding| Leg {
        lots: 0,
        realized: whole(realized),
        open: whole(0),
        funding: whole(funding),
        isolated: true,
    };
    let legs = BTreeMap::from([
        ("alice-debtor".to_owned(), flat(0, -2)),
        ("alice-profit".to_owned(), flat(2, 0)),
        ("bob-profit".to_owned(), flat(0, 2)),
    ]);
    let cash = legs.keys().map(|key| (key.clone(), whole(0))).collect();
    let market = Market {
        mark: whole(100),
        funding_index: whole(0),
        maintenance_bps: 500,
        available: whole(2),
        legs,
        verified_debtors: BTreeSet::from(["alice-debtor".to_owned()]),
        prior_adjustments: vec![],
    };
    let mut book = Book::with_precision(
        Snapshot {
            vault: whole(2),
            surplus: whole(0),
            cash,
            markets: BTreeMap::from([(1, market)]),
        },
        1,
        Precision::InternalUnit(whole(1)),
    )
    .unwrap();
    book.apply(Step::Collect("alice-debtor")).unwrap();
    assert_eq!(book.market().legs["alice-debtor"].funding, whole(-2));
    assert_eq!(book.market().legs["alice-profit"].realized, whole(2));
    book.apply(Step::WriteOff("alice-debtor")).unwrap();
    let bindings = [
        ("alice-debtor", "alice", 1),
        ("alice-profit", "alice", 2),
        ("bob-profit", "bob", 3),
    ]
    .map(|(source, owner, ordinal)| IsolatedBinding {
        source,
        owner,
        position: [ordinal; 32],
        sequence: 1,
        capital: CapitalScope::Trader([ordinal; 32]),
    });
    let registry = Registry::from_prepared_isolated(&book, &bindings).unwrap();
    let witnesses: Vec<_> = bindings
        .iter()
        .map(|b| Some((Origin::Isolated(b.position), b.sequence)))
        .collect();
    assert!(Registry::from_prepared_isolated(&book, &bindings[..2]).is_err());
    let mut duplicate = bindings.clone();
    duplicate[2].source = duplicate[1].source;
    assert!(Registry::from_prepared_isolated(&book, &duplicate).is_err());
    let scope = Scope {
        market: 1,
        generation: 1,
        registry_revision: registry.revision(),
        mark: 100,
        funding_epoch: 0,
        funding_index: 0,
        policy_revision: 1,
    };
    let mut cursor = registry.freeze(scope.clone()).unwrap();
    cursor.visit(&scope, 0, &witnesses).unwrap();
    let (faces, principal) = cursor.completed().unwrap();
    assert_eq!(
        (
            faces["alice"].clone(),
            faces["bob"].clone(),
            principal.clone()
        ),
        (whole(2), whole(2), whole(0))
    );
    cursor.distribute(whole(2)).unwrap().audit().unwrap();
    // Split Alice's two units across two independent sources. Each half-unit award
    // alone would round to zero. Her combined unit must survive with both locks.
    let mut split = book.clone();
    split
        .market_mut()
        .legs
        .get_mut("alice-profit")
        .unwrap()
        .realized = whole(1);
    let sibling = split.market().legs["alice-profit"].clone();
    split
        .market_mut()
        .legs
        .insert("alice-third".into(), sibling);
    split.state.cash.insert("alice-third".into(), whole(0));
    let mut extra = bindings.to_vec();
    extra.push(IsolatedBinding {
        source: "alice-third",
        owner: "alice",
        position: [4; 32],
        sequence: 1,
        capital: CapitalScope::Trader([4; 32]),
    });
    let multi = Registry::from_prepared_isolated(&split, &extra).unwrap();
    let s = Scope {
        registry_revision: multi.revision(),
        ..scope.clone()
    };
    let mut c = multi.freeze(s.clone()).unwrap();
    let mut entries = witnesses.clone();
    entries.push(Some((Origin::Isolated([4; 32]), 1)));
    c.visit(&s, 0, &entries).unwrap();
    let mut awards = c.distribute(whole(2)).unwrap();
    assert!(awards.dust.is_zero());
    let mut cleared = BTreeMap::new();
    for id in [2, 4] {
        cleared.insert(
            CapitalScope::Trader([id; 32]),
            census::CapitalEvidence {
                owner: "alice".into(),
                status: census::CapitalStatus::FreeOfObligations,
            },
        );
        if id == 2 {
            assert!(awards.fund_joint(&s, "alice", "alice", &cleared).is_err());
        }
    }
    awards.fund_joint(&s, "alice", "alice", &cleared).unwrap();
    assert!(awards.fund_joint(&s, "alice", "alice", &cleared).is_err());
    awards.audit().unwrap();
    book.apply(Step::Seal).unwrap();
    assert_eq!(book.terms().unwrap().gross, whole(4));
    for id in ["alice-profit", "bob-profit"] {
        redeem(&mut book, id, whole(2));
        assert_eq!(book.cash(id), Some(&whole(1)));
    }
    assert_eq!(book.cash("alice-debtor"), Some(&whole(0)));
}

#[test]
fn uncovered_source_debt_keeps_its_owner_when_a_funded_receiver_takes_only_exposure() {
    let mut cases: Owners<Input> =
        serde_json::from_str(include_str!("../../uninsured-receiver.json")).unwrap();
    for (name, long, short) in [
        ("long", "receiver", "winner"),
        ("short", "winner", "receiver"),
    ] {
        let mut w = Book::from_snapshot(cases.remove(name).unwrap().state(), 1).unwrap();
        settle(&mut w);
        assert_eq!(w.terms().unwrap().gross, atom(2));
        assert_eq!(w.terms().unwrap().initial_reserve, atom(1));
        assert_eq!(w.cash("receiver"), Some(&atom(100)));
        assert_eq!(w.historical("winner"), atom(1));
        reject(
            &mut w,
            Step::Redeem {
                owner: "winner",
                signer: "winner",
                face: atom(2),
            },
        );
        w.apply(Step::CloseAtCutoff {
            long,
            short,
            lots: 1,
        })
        .unwrap();
        redeem(&mut w, "winner", atom(2));
        assert_eq!(w.cash("winner"), Some(&atom(21)));
        assert_eq!(w.cash("receiver"), Some(&atom(100)));
        assert!(w.terms().unwrap().remaining.is_zero());
    }
}
