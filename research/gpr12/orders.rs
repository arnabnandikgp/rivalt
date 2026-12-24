//! Release-core transition control. Local review metadata only.
use rivalt_v03_core::{
    intents::{Placement, Status},
    risk::Snapshot,
    routing::Participant,
    Position, SCALE as U,
};

// The same reservation and quantity can recur. Require a fresh write sequence.
// A production registry would have to transactionally enforce every increment.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Facts {
    sequence: u64,
    held: u64,
    q: i128,
    cash: u64,
}
impl Facts {
    fn commit(&mut self, held: u64, q: i128, fee: u64) {
        let old = *self;
        self.held = held;
        self.sequence += 1;
        self.q = q;
        self.cash -= fee;
        assert!(held <= self.cash);
        assert_ne!(old, *self);
    }
}

fn check_wallet() {
    use rivalt_v03_core::risk::portfolio_funded;
    let live = Snapshot {
        price: 92 * U,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let long = Position::default().fill(1, 100 * U, 0).unwrap();
    let short = Position::default().fill(-1, 100 * U, 0).unwrap();
    let positions = [(0, long, live), (14, long, live)];
    let full = portfolio_funded(10 * U, 0, &positions).unwrap();
    assert_eq!((full.equity, full.eligible), (-6 * U, -6 * U));
    for leg in positions {
        assert_eq!(portfolio_funded(10 * U, 0, &[leg]).unwrap().equity, 2 * U);
    }
    let hedged = [(0, short, live), (14, long, live)];
    let funded = portfolio_funded(10 * U + 1, 1, &hedged).unwrap();
    // Peer profit can improve equity but cannot fund this loss.
    assert_eq!((funded.equity, funded.eligible), (10 * U + 1, U + 1));
    let changed = [
        (
            0,
            short,
            Snapshot {
                price: 110 * U,
                ..live
            },
        ),
        (14, long, live),
    ];
    assert_eq!(
        portfolio_funded(10 * U + 1, 1, &changed).unwrap().equity,
        -8 * U + 1
    );
    println!("complete-wallet cash, reservation and peer repricing checked");
}
fn main() {
    check_wallet();
    assert_eq!(U, 1_000_000_000_000);
    let mark = Snapshot {
        price: 100 * U,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let long = Position::default().fill(3, 100 * U, 0).unwrap();
    let legs = [(14, long, mark)];
    let participant = |reserved, restricted| Participant {
        id: [4; 32],
        cash: 200,
        funded_fraction: 0,
        reserved,
        extra_risk_reservation: 0,
        legs: &legs,
        restricted_markets: if restricted { &[14] } else { &[] },
        base_limit: 10,
    };
    let sibling = 7;
    let add = Placement {
        market: 14,
        signed_lots: 2,
        limit_price: 100 * U,
        max_fee: 3,
        reduce_only: false,
    };
    let reduce = Placement {
        market: 14,
        signed_lots: -2,
        limit_price: 100 * U,
        max_fee: 3,
        reduce_only: true,
    };
    assert!(add.reserve(participant(sibling, true), 9).is_err());
    let mut transitions = 0;
    for expired in [false, true] {
        let mut row = Facts {
            sequence: 2,
            held: sibling,
            q: 3,
            cash: 200,
        };
        let reviewed = row;
        let (order, total) = add.reserve(participant(row.held, false), 9).unwrap();
        assert_eq!(total, 30);
        row.commit(total, 3, 0);
        let saved = row;
        assert!(order.replace(1, 9, &add, participant(total, true)).is_err());
        assert_eq!(row, saved);
        let (new, total) = order
            .replace(1, 9, &reduce, participant(total, true))
            .unwrap();
        assert_eq!((total, new.revision), (10, 2));
        row.commit(total, 3, 0);
        assert!(new.cancel(1, total, expired).is_err());
        let (end, other) = new.cancel(2, total, expired).unwrap();
        row.commit(other, 3, 0);
        assert_eq!(
            end.status,
            if expired {
                Status::Expired
            } else {
                Status::Cancelled
            }
        );
        assert_eq!(
            Facts {
                sequence: reviewed.sequence,
                ..row
            },
            reviewed
        );
        assert_ne!(row, reviewed);
        assert!(end.cancel(3, other, expired).is_err());
        let (a, held) = reduce.reserve(participant(row.held, true), 10).unwrap();
        row.commit(held, 3, 0);
        assert!(a.fill(1, 9, 1, 1, held, true).is_err());
        let (part, held) = a.fill(1, 10, 1, 1, held, true).unwrap();
        let after = long.fill(-1, mark.price, 0).unwrap();
        let opposite = Position::default()
            .fill(-3, mark.price, 0)
            .unwrap()
            .fill(1, mark.price, 0)
            .unwrap();
        assert_eq!(after.q + opposite.q, 0);
        row.commit(held, after.q, 1);
        assert_eq!((part.remaining, row.held, row.cash), (1, 9, 199));
        let (end, held) = part.cancel(2, held, expired).unwrap();
        row.commit(held, after.q, 0);
        assert_eq!(
            (row.cash + 1, row.held, end.held().unwrap()),
            (200, sibling, 0)
        );
        transitions += row.sequence - reviewed.sequence;
    }
    println!("{transitions} transitions checked, sibling reservation intact");
}
