use rivalt_v03_core::obligations::{
    observe,
    scan::{finish, Directory, Member, Scan, Scope, PAGE_LIMIT},
    Contribution, Layout, Shard, SlotState,
};
use rivalt_v03_core::{Error, Position, SCALE};

fn scope(shards: u16) -> Scope {
    Scope {
        layout: Layout { market: 7, shards },
        epoch: 1,
        policy: 2,
    }
}

fn directory(s: Scope, shard: u16, members: u64) -> Directory {
    Directory {
        layout: s.layout,
        shard,
        incarnation: 1,
        revision: 1,
        members,
    }
}

fn member(shard: u16, ordinal: u64, value: Contribution) -> Member {
    Member {
        shard,
        ordinal,
        value,
    }
}

fn amount(atoms: i128) -> Contribution {
    Contribution::slot(SlotState {
        position: Position {
            trading: atoms * SCALE,
            ..Position::default()
        },
        ..SlotState::default()
    })
    .unwrap()
}

#[test]
fn interrupted_and_misordered_pages_preserve_previous_cursor() {
    let s = scope(1);
    let d = directory(s, 0, 3);
    let first = member(0, 0, amount(3));
    let second = member(0, 1, amount(5));
    let third = member(0, 2, amount(7));
    let start = Scan::start(s, d).unwrap();
    assert_eq!(start.advance(s, d, &[]), Err(Error::Bounds));
    assert_eq!(
        start.advance(s, d, &[first; PAGE_LIMIT + 1]),
        Err(Error::Bounds)
    );
    let saved = start.advance(s, d, &[first]).unwrap();
    assert!(finish(s, &[d], &[saved]).is_err());
    for invalid in [
        first,
        second,
        member(1, 2, amount(7)),
        member(0, 3, amount(7)),
    ] {
        assert!(saved.advance(s, d, &[second, invalid]).is_err());
    }
    assert_eq!(saved.cursor(), 1);
    let done = saved.advance(s, d, &[second, third]).unwrap();
    assert!(done.advance(s, d, &[member(0, 3, amount(7))]).is_err());
    assert_eq!(
        finish(s, &[d], &[done]).unwrap().flat_credit(),
        Some(15 * SCALE as u128)
    );
}

#[test]
fn final_observation_rechecks_directory_and_policy_even_when_counts_match() {
    let s = scope(2);
    let d = directory(s, 0, 1);
    let e = directory(s, 1, 0);
    let slot = member(0, 0, amount(5));
    let start = Scan::start(s, d).unwrap();
    let done = start.advance(s, d, &[slot]).unwrap();
    let empty = Scan::start(s, e).unwrap();
    for changed in [
        Directory { revision: 2, ..d },
        Directory {
            incarnation: 2,
            ..d
        },
        Directory { members: 0, ..d },
    ] {
        assert!(start.advance(s, changed, &[slot]).is_err());
        assert!(finish(s, &[changed, e], &[done, empty]).is_err());
    }
    for updated in [Scope { epoch: 2, ..s }, Scope { policy: 3, ..s }] {
        assert!(start.advance(updated, d, &[slot]).is_err());
        assert!(finish(updated, &[d, e], &[done, empty]).is_err());
    }
    assert!(finish(s, &[d], &[done]).is_err());
    assert!(finish(s, &[e, d], &[empty, done]).is_err());
    assert!(finish(s, &[d, d], &[done, done]).is_err());
    assert!(finish(s, &[d, e], &[done, done]).is_err());
    assert!(finish(s, &[d, e], &[done, empty]).is_ok());
}

fn run_scan(s: Scope, d: Directory, members: &[Member]) -> Scan {
    let mut work = Scan::start(s, d).unwrap();
    for page in members.chunks(PAGE_LIMIT) {
        work = work.advance(s, d, page).unwrap();
    }
    work
}

#[test]
fn mixed_populations_match_rolling_accounting_before_and_after_local_restart() {
    for size in [24usize, 25, 1_000, 10_000] {
        for width in [1u16, 8, 32] {
            let s = scope(width);
            let mut shards: Vec<_> = (0..width)
                .map(|i| Shard::empty(s.layout, i).unwrap())
                .collect();
            let mut rows = vec![Vec::new(); width as usize];
            for i in 0..size {
                let j = i % width as usize;
                let value = match i % 7 {
                    0 => Contribution::RECEIPT,
                    1 => amount(-3),
                    2 => Contribution::slot(SlotState {
                        orders: 1,
                        ..SlotState::default()
                    })
                    .unwrap(),
                    3 => Contribution::slot(SlotState {
                        position: Position::default().fill(1, 100 * SCALE, 0).unwrap(),
                        ..SlotState::default()
                    })
                    .unwrap(),
                    4 => Contribution::slot(SlotState {
                        funded_fraction: 1,
                        ..SlotState::default()
                    })
                    .unwrap(),
                    5 => Contribution::slot(SlotState {
                        cross: true,
                        reserved_atoms: 2,
                        ..SlotState::default()
                    })
                    .unwrap(),
                    _ => amount(i as i128 + 1),
                };
                let n = rows[j].len();
                rows[j].push(member(j as u16, n as u64, value));
                let prior = shards[j];
                shards[j] = prior
                    .replace(prior.sequence(), Contribution::EMPTY, value)
                    .unwrap();
            }
            let mut dirs: Vec<_> = rows
                .iter()
                .enumerate()
                .map(|(i, r)| directory(s, i as u16, r.len() as u64))
                .collect();
            let mut scans: Vec<_> = dirs
                .iter()
                .zip(&rows)
                .map(|(d, r)| run_scan(s, *d, r))
                .collect();
            let total = finish(s, &dirs, &scans).unwrap();
            assert_eq!(total, observe(s.layout, &shards).unwrap());
            assert!(total.flat_credit().is_none());
            let pages: usize = rows.iter().map(|r| r.len().div_ceil(PAGE_LIMIT)).sum();
            // A finalized receipt changes one directory while every other scan is saved.
            dirs[0].revision += 1;
            let old = rows[0][0].value;
            rows[0][0].value = amount(10);
            let first = shards[0];
            shards[0] = first.replace(first.sequence(), old, amount(10)).unwrap();
            assert!(finish(s, &dirs, &scans).is_err());
            scans[0] = run_scan(s, dirs[0], &rows[0]);
            let after = finish(s, &dirs, &scans).unwrap();
            assert_eq!(after, observe(s.layout, &shards).unwrap());
            assert_eq!(after.receipts + 1, total.receipts);
            assert_eq!(after.credit_units, total.credit_units + 10 * SCALE as u128);
            println!(
                "members={size} shards={width} pages={pages} reread={} retried_pages={}",
                rows[0].len(),
                rows[0].len().div_ceil(PAGE_LIMIT)
            );
        }
    }
}
