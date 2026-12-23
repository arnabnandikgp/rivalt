//! Economic composition in one synthetic ledger, using release planners directly.
//! This does not teach the signed adapter to enumerate a cross portfolio or
//! spend from a collective reservation. The bank must decline those histories.
use rivalt_v03_core::{
    adl,
    cohort::FundedCohort,
    receipt::Receipt,
    resolution::{DrawBudget, InsuranceBalances},
    risk::{portfolio, Snapshot},
    settlement::{collect, collect_portfolio, fund},
    takeover::{value, Receiver},
    Position, SCALE as U,
};
use rivalt_vault_common::epoch::{settle, Book};

fn open(q: i128, entry: i128, index: i128) -> Position {
    Position::default().fill(q, entry * U, index * U).unwrap()
}

fn flat(debt: i128) -> Position {
    Position {
        trading: -debt * U,
        ..Position::default()
    }
}

#[test]
fn common_cut_with_pending_receipt_and_cross_collection() {
    let m = Snapshot {
        price: 98 * U,
        index: -2 * U,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let (btc, eth) = (13, 14);
    let cell = FundedCohort {
        members: 2,
        generation: 7,
        q: 2,
        w: 200 * U,
        cash: (20 * U) as u128,
    };
    let (prior, j) = Receipt::commit(cell, 98 * U, 102 * U, m, 0, 4).unwrap();
    let r = prior.reserves();
    assert_eq!(
        (r.available_units, r.claim_units, r.refund_units),
        (16 * U, 4 * U, 4 * U)
    );
    assert!(prior.finalize(0).is_err());
    // The old receiver took both lots. Its opposite still owns twenty of
    // ordinary, unsealed open gain. No part of that gain is a prior award.
    let old_rec = open(2, 98, -2);
    let old_short = open(-2, 108, -2);
    let d = open(4, 120, 0);
    let maker = open(-2, 120, 0);
    let q = old_rec.q + old_short.q + 2 * maker.q;
    assert_eq!(q + d.q, 0);
    let claim = |p: Position| portfolio(0, 0, &[(eth, p, m)]).unwrap().equity;
    assert_eq!(
        (claim(old_rec), claim(old_short), claim(d), claim(maker)),
        (0, 20 * U, -80 * U, 40 * U)
    );
    // Paired cross obligations have matching flat creditors. A smaller
    // cross wallet must stay in default review. Do not borrow from BTC.
    let rows = [(btc, flat(6), m), (eth, flat(4), m)];
    let (_, scarce) = collect_portfolio(8, 0, &rows).unwrap();
    assert_eq!(
        (
            scarce[0].pool_subatoms,
            scarce[1].pool_subatoms,
            claim(scarce[1].position)
        ),
        (6 * U, 2 * U, -2 * U)
    );
    let (free, paid) = collect_portfolio(10, 0, &rows).unwrap();
    assert_eq!(
        (free, paid[0].pool_subatoms, paid[1].pool_subatoms),
        (0, 6 * U, 4 * U)
    );
    assert!(paid.iter().all(|r| r.position == Position::default()));
    let eth_cross = paid[1].pool_subatoms / U;
    let backer = Receiver {
        position: Position::default(),
        committed_cash: 100,
        reserved_cash: 0,
        max_base: 4,
        reserved_base: 0,
        stress_atoms: 2,
    };
    assert!(value(eth, m, d, 48, 1, backer).is_err());
    assert!(value(
        eth,
        m,
        d,
        48,
        0,
        Receiver {
            reserved_base: 1,
            ..backer
        }
    )
    .is_err());
    for p in [maker, old_short, old_rec] {
        assert!(adl::full_pair(m, d, 48 * U, p, 0).is_err());
    }
    let take = value(eth, m, d, 48, 0, backer).unwrap();
    assert_eq!((take.equity, q + take.receiver_after.q), (-32 * U, 0));
    // Pay due funding from each maker before reducing the face of gains.
    let charge = collect(maker, m.price, m.index, 50, 0, 0).unwrap();
    assert_eq!(
        (charge.cash, charge.pool, claim(charge.position)),
        (46, 4, 44 * U)
    );
    let faces = [
        claim(old_short) / U,
        eth_cross,
        claim(charge.position) / U,
        claim(charge.position) / U,
    ];
    let gross = faces.iter().sum::<i128>();
    assert_eq!(gross, 112);
    // Include both capital owners, committed receiver capital and idle LP cash.
    // Old pair collateral that never moves is excluded on both sides.
    let original = 20 + 30 + 10 + 48 + 50 + 50 + 100 + 61;
    for equities in [[U, -U], [-U, U]] {
        let mut receipt = prior;
        let (mut t, mut s, mut x) = (j.claims, j.resources, j.adjustment);
        let mut released = 0;
        for equity in equities {
            let (next, delta) = receipt.materialize(equity).unwrap();
            receipt = next;
            released += equity.max(0) / U;
            t += delta.claims;
            s += delta.resources;
            x += delta.adjustment;
            assert_eq!(t - s + x, 0);
        }
        let finish = receipt.finalize(0).unwrap();
        assert_eq!(finish.refund_atoms, 3);
        let old_available = (r.available_units + finish.release_units) / U;
        assert_eq!(
            (s + finish.journal.resources, x + finish.journal.adjustment),
            (old_available * U, 0)
        );
        let capital = 30 - r.draw_atoms + finish.refund_atoms;
        let collected = old_available + eth_cross + 48 + 2 * charge.pool;
        let fund_before = InsuranceBalances {
            market: eth,
            custody_shard: 0,
            budget: DrawBudget {
                funding_epoch: 1,
                limit_atoms: 8,
                drawn_atoms: r.draw_atoms,
            },
            insurance_tokens: capital,
            insurance_funded: capital,
            custody_tokens: original - capital,
            available_units: collected * U,
            refund_units: 0,
        };
        let draw = fund_before.drawable_atoms(1).unwrap();
        assert_eq!((draw, collected, gross - collected), (4, 80, 32));
        let (_, after, posting) = fund_before.reserve(draw * U, 1).unwrap();
        assert_eq!(after.drawable_atoms(1).unwrap(), 0);
        let held = collected + draw;
        let rights = faces.map(|f| {
            assert_eq!(f * held % gross, 0);
            f * held / gross
        });
        assert_eq!(rights, [15, 3, 33, 33]);
        let loss = faces.iter().zip(rights).map(|(f, a)| f - a).sum::<i128>();
        let claims = rights.iter().sum::<i128>();
        let adjustment = posting.adjustment + take.equity + loss * U;
        assert_eq!(claims * U - held * U + adjustment, 0);
        assert_eq!(
            released + after.insurance_tokens + 6 + held + 2 * charge.cash + 100 + 61,
            original
        );
        // The external pool's two equal owners cannot turn the unpaid 33
        // into idle cash. Only after an actual close and authorized payment.
        let mut p = open(-2, 98, -2);
        p.trading = rights[3] * U;
        let h = portfolio(charge.cash, 0, &[(eth, p, m)]).unwrap();
        assert_eq!((h.equity, h.eligible), (79 * U, 46 * U));
        let mut b = Book::default();
        for x in &mut b.0[..2] {
            x.shares = 50;
        }
        b.request(0, 50, 5, 5000, 100).unwrap();
        assert!(settle(&b, 140, 61, false).is_err());
        let (closed, willing) =
            rivalt_v03_core::matched_fill(p, Position::default(), 2, m.price, m.index).unwrap();
        assert_eq!((closed.q, willing.q), (0, -2));
        let paid = fund(closed, m.price, m.index, charge.cash, held, 33, 33, false).unwrap();
        assert_eq!((paid.cash, paid.pool), (79, 51));
        assert_eq!(paid.cash + paid.pool, charge.cash + held);
        assert_eq!(paid.pool, rights[..3].iter().sum::<i128>());
        let nav = u64::try_from(paid.cash + 61).unwrap();
        let epoch = settle(&b, nav, nav, false).unwrap();
        assert_eq!((epoch.reserve, epoch.book.supply().unwrap()), (70, 50));
    }
}
