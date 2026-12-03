//! L09/L10 host measurements. Use the signed RPC runs for packet, CU and scheduling data.
use rivalt_v03_core::{
    cohort::FundedCohort,
    default::{MarketPolicy, SettlementStatus},
    receipt::{Closure, FrozenMember, Generation},
    risk::{FundedContribution, Snapshot},
    takeover::Receiver,
    Error, Position, SCALE as S,
};
use std::time::Instant;

fn snapshot() -> Snapshot {
    Snapshot {
        price: 100 * S,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    }
}
fn receiver(limit: i128) -> Receiver {
    Receiver {
        position: Position::default(),
        committed_cash: 20 * limit,
        reserved_cash: 0,
        max_base: limit,
        reserved_base: 0,
        stress_atoms: 0,
    }
}
fn generation(key: i128, width: i128) -> Generation {
    let tick = key.div_euclid(width);
    Generation {
        market: 0,
        custody_shard: 0,
        risk_shard: 0,
        short: false,
        page: tick.div_euclid(64) as i64,
        offset: tick.rem_euclid(64) as u8,
        incarnation: 1,
        generation: 1,
    }
}
fn plan(
    cell: FundedCohort,
    origin: Generation,
    width: i128,
    lane: Receiver,
) -> Result<Closure, Error> {
    let policy = MarketPolicy {
        market: 0,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let (closure, delta) = Closure::plan(origin, width, cell, snapshot(), policy, lane, 0, 0, 0)?;
    assert_eq!(delta.claims, cell.cash as i128);
    assert_eq!((delta.resources, delta.adjustment), (delta.claims, 0));
    Ok(closure)
}
fn fixed_quantity(count: usize) {
    let total = 10000;
    let q = total / count as i128;
    let pos = Position {
        q,
        basis: q * 100 * S,
        ..Default::default()
    };
    let width = S;
    let origin = generation(98 * S, width);
    let mut cell = FundedCohort::default();
    let mut members = Vec::with_capacity(count);
    let start = Instant::now();
    for _ in 0..count {
        let funded_units = 2 * q * S;
        cell = cell
            .insert(
                FundedContribution::from_funded(pos, funded_units).unwrap(),
                total as u64,
            )
            .unwrap();
        members.push(Some(FrozenMember {
            origin,
            position: pos,
            funded_units,
            reserved_atoms: 0,
        }));
    }
    assert_eq!(
        (cell.q, cell.w, cell.cash),
        (total, 98 * total * S, (2 * total * S) as u128)
    );
    let setup_ns = start.elapsed().as_nanos();
    let start = Instant::now();
    let mut closure = plan(cell, origin, width, receiver(total)).unwrap();
    let commit_ns = start.elapsed().as_nanos();
    assert_eq!(closure.receiver_after.q, total);
    assert_eq!(closure.receipt.signed_remaining(), 2 * total * S);
    let start = Instant::now();
    let mut paid = 0;
    for member in members.iter_mut().rev() {
        let (p, _) = closure.materialize(member).unwrap();
        assert!(member.is_none());
        assert_eq!(p, 2 * q * S);
        paid += p;
    }
    let materialize_ns = start.elapsed().as_nanos();
    assert_eq!(paid, 2 * total * S);
    assert!(closure.materialize(&mut members[0]).is_err());
    assert_eq!(closure.receipt.finalize(0).unwrap().refund_atoms, 0);
    println!("population,{count},{setup_ns},{commit_ns},{materialize_ns}");
}

fn queued(count: usize) {
    let width = S / 1000;
    let mut lane = receiver((count / 2) as i128);
    let mut closures = Vec::new();
    let mut held = Vec::new();
    let mut latencies = Vec::new();
    let start = Instant::now();
    for i in 0..count {
        // The 1,000 different cells at these keys are fully breached at one price.
        let cost = 100 * S + (i as i128) * width;
        let pos = Position {
            q: 1,
            basis: cost,
            ..Default::default()
        };
        let key = cost - 2 * S;
        let origin = generation(key, width);
        let cell = FundedCohort::default()
            .insert(FundedContribution::from_funded(pos, 2 * S).unwrap(), 1)
            .unwrap();
        match plan(cell, origin, width, lane) {
            Ok(c) => {
                lane.position = c.receiver_after;
                closures.push((c, pos));
                latencies.push(start.elapsed().as_nanos());
            }
            Err(Error::ReceiverCapacity) => held.push((cell, origin, pos)),
            Err(e) => panic!("unexpected refusal {e:?}"),
        }
    }
    let first_ns = start.elapsed().as_nanos();
    assert_eq!(lane.position.q, lane.max_base);
    assert_eq!(closures.len() + held.len(), count);
    let backlog = held.len();
    // A second independently funded receiver is made available; retry only pending cells.
    let mut next = receiver(backlog as i128);
    for (cell, origin, pos) in held {
        let c = plan(cell, origin, width, next).unwrap();
        next.position = c.receiver_after;
        closures.push((c, pos));
        latencies.push(start.elapsed().as_nanos());
    }
    let drained_ns = start.elapsed().as_nanos();
    let mut unique = std::collections::BTreeSet::new();
    let mut paid = 0;
    for (mut c, pos) in closures {
        assert!(unique.insert((c.origin.page, c.origin.offset)));
        let mut m = Some(FrozenMember {
            origin: c.origin,
            position: pos,
            funded_units: 2 * S,
            reserved_atoms: 0,
        });
        paid += c.materialize(&mut m).unwrap().0;
        assert!(c.materialize(&mut m).is_err());
        assert_eq!(c.receipt.finalize(0).unwrap().refund_atoms, 0);
    }
    assert_eq!(lane.position.q + next.position.q, count as i128);
    assert_eq!(
        paid,
        count as i128 * 2 * S - (count as i128 - 1) * count as i128 / 2 * width
    );
    println!(
        "queue,{count},{backlog},{first_ns},{drained_ns},{}",
        latencies[count * 95 / 100 - 1]
    );
}
fn main() {
    for _ in 0..4 {
        for count in [1, 10, 100, 1000, 10000] {
            fixed_quantity(count);
        }
        queued(1000);
    }
}
