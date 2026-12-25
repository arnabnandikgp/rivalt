use rivalt_v03_core::obligations::{
    live::{observe, OrderedScan, Record, Register},
    scan::{Scope, PAGE_LIMIT},
    Contribution, Layout, SlotState,
};
use rivalt_v03_core::{Position, SCALE};

fn scope(shards: u16) -> Scope {
    Scope {
        layout: Layout { market: 8, shards },
        epoch: 1,
        policy: 2,
    }
}

fn slot(id: u64, shard: u16, amount: i128) -> Record {
    let mut address = [0; 32];
    address[24..].copy_from_slice(&id.to_be_bytes());
    Record {
        address,
        shard,
        market: 8,
        generation: 1,
        value: Contribution::slot(SlotState {
            position: Position {
                trading: amount * SCALE,
                ..Position::default()
            },
            ..SlotState::default()
        })
        .unwrap(),
    }
}

fn page(s: Scope, register: Register, records: &[Record]) -> OrderedScan {
    records
        .chunks(PAGE_LIMIT)
        .fold(OrderedScan::start(s, register).unwrap(), |a, chunk| {
            a.advance(s, register, chunk).unwrap()
        })
}

fn change(r: Register, old: Option<Record>, new: Record) -> Register {
    r.replace(r.directory(), old, new).unwrap()
}

#[test]
fn live_generations_and_equal_claim_replacements_invalidate_completed_work() {
    let s = scope(1);
    let fresh = Register::new(s.layout, 0, 1).unwrap();
    let a = slot(0, 0, 50);
    let b = slot(1, 0, 50);
    let r = change(fresh, None, a);
    let work = page(s, r, &[a]);
    let verify = |v| observe(s.layout, &[v], Some((s, &[work])));
    let same = Record { generation: 2, ..a };
    let rolled = change(r, Some(a), same);
    assert_eq!(
        verify(r).unwrap(),
        observe(s.layout, &[rolled], None).unwrap()
    );
    assert!(verify(rolled).is_err());
    assert!(rolled.replace(r.directory(), Some(same), a).is_err());
    assert!(rolled.replace(rolled.directory(), Some(same), a).is_err());
    assert!(r.replace(r.directory(), Some(a), b).is_err());
    let retired = change(r, Some(a), slot(0, 0, 0));
    assert_eq!(retired.directory().members, 0);
    let moved = change(retired, None, b);
    assert_eq!(
        verify(r).unwrap(),
        observe(s.layout, &[moved], None).unwrap()
    );
    assert!(verify(moved).is_err());
    let recreated = change(Register::new(s.layout, 0, 2).unwrap(), None, a);
    assert!(verify(recreated).is_err());
    assert_eq!(change(r, Some(a), a), r);
    assert_eq!(change(r, None, slot(2, 0, 0)), r);
}

#[test]
fn strict_order_survives_a_page_boundary_and_a_failed_tail() {
    let s = scope(1);
    let a = slot(1, 0, 5);
    let b = slot(2, 0, 5);
    let c = slot(3, 0, 5);
    let r = [a, b, c]
        .into_iter()
        .fold(Register::new(s.layout, 0, 1).unwrap(), |r, v| {
            change(r, None, v)
        });
    let saved = page(s, r, &[a]);
    for bad in [
        a,
        b,
        slot(3, 0, 0),
        slot(3, 1, 5),
        Record { market: 7, ..c },
        Record { generation: 0, ..c },
    ] {
        assert!(saved.advance(s, r, &[b, bad]).is_err());
        assert_eq!(saved.last(), Some(a.address));
    }
    assert!(saved.advance(s, r, &[c, b]).is_err());
    assert!(saved.advance(s, r, &[]).is_err());
    assert!(saved.advance(s, r, &[a; PAGE_LIMIT + 1]).is_err());
    let compare = |v| observe(s.layout, &[r], Some((s, &[v])));
    assert!(compare(saved).is_err());
    assert!(compare(saved.advance(s, r, &[b, slot(3, 0, 6)]).unwrap()).is_err());
    assert_eq!(
        compare(saved.advance(s, r, &[b, c]).unwrap())
            .unwrap()
            .flat_credit(),
        Some(15 * SCALE as u128)
    );
}

#[test]
fn per_shard_comparison_catches_offsetting_changes() {
    let s = scope(2);
    let a = slot(1, 0, 4);
    let b = slot(2, 1, 6);
    let r = change(Register::new(s.layout, 0, 1).unwrap(), None, a);
    let t = change(Register::new(s.layout, 1, 1).unwrap(), None, b);
    let total = observe(s.layout, &[r, t], None).unwrap();
    assert_eq!(total.flat_credit(), Some(10 * SCALE as u128));
    let swapped = [page(s, r, &[slot(1, 0, 6)]), page(s, t, &[slot(2, 1, 4)])];
    assert!(observe(s.layout, &[r, t], Some((s, &swapped))).is_err());
    let ok = [page(s, r, &[a]), page(s, t, &[b])];
    assert!(observe(s.layout, &[t, r], None).is_err());
    assert!(observe(s.layout, &[r], None).is_err());
    assert!(observe(s.layout, &[r, t], Some((s, &ok[..1]))).is_err());
    assert!(observe(s.layout, &[r, t], Some((Scope { epoch: 2, ..s }, &ok))).is_err());
    assert_eq!(observe(s.layout, &[r, t], Some((s, &ok))).unwrap(), total);
}

#[test]
fn retired_history_costs_no_pages_and_late_receipts_require_one_restart() {
    for n in [24u64, 25, 1000, 10_000] {
        for count in [1u16, 8, 32] {
            let s = scope(count);
            let mut registers: Vec<_> = (0..count)
                .map(|i| Register::new(s.layout, i, 1).unwrap())
                .collect();
            let mut rows = vec![Vec::new(); usize::from(count)];
            for id in 0..n {
                let shard = (id % u64::from(count)) as u16;
                let i = usize::from(shard);
                let r = slot(id, shard, 1);
                registers[i] = change(registers[i], None, r);
                rows[i].push(r);
            }
            let mut work: Vec<_> = registers
                .iter()
                .zip(&rows)
                .map(|(&r, b)| page(s, r, b))
                .collect();
            let total = observe(s.layout, &registers, Some((s, &work))).unwrap();
            assert_eq!(total.flat_credit(), Some(u128::from(n) * SCALE as u128));
            let receipt = Record {
                value: Contribution::RECEIPT,
                ..slot(n, 0, 0)
            };
            registers[0] = change(registers[0], None, receipt);
            rows[0].push(receipt);
            assert!(observe(s.layout, &registers, Some((s, &work))).is_err());
            work[0] = page(s, registers[0], &rows[0]);
            assert_eq!(
                observe(s.layout, &registers, Some((s, &work)))
                    .unwrap()
                    .receipts,
                1
            );
            for (i, b) in rows.iter().enumerate() {
                for &r in b {
                    registers[i] = change(
                        registers[i],
                        Some(r),
                        Record {
                            value: Contribution::EMPTY,
                            ..r
                        },
                    );
                }
                assert_eq!(registers[i].directory().members, 0);
                work[i] = page(s, registers[i], &[]);
            }
            assert_eq!(
                observe(s.layout, &registers, Some((s, &work)))
                    .unwrap()
                    .flat_credit(),
                Some(0)
            );
        }
    }
}

#[test]
fn persisted_register_has_a_fixed_independent_wire_format() {
    let s = scope(8);
    let mut r = Register::new(s.layout, 3, 9).unwrap();
    let mut bytes = [0; Register::LEN];
    for record in [
        slot(1, 3, 100),
        slot(2, 3, -7),
        Record {
            value: Contribution::RECEIPT,
            ..slot(3, 3, 0)
        },
    ] {
        r = change(r, None, record);
        r.encode(&mut bytes).unwrap();
        assert_eq!(Register::decode(s.layout, 3, &bytes).unwrap(), r);
    }
    assert_eq!(bytes.len(), 120);
    assert_eq!(&bytes[..8], b"RIVLREG1");
    assert_eq!(&bytes[16..24], &9u64.to_le_bytes());
    assert_eq!(&bytes[24..32], &4u64.to_le_bytes());
    assert_eq!(&bytes[32..40], &3u64.to_le_bytes());
    assert_eq!(&bytes[80..88], &1u64.to_le_bytes());
    assert_eq!(&bytes[88..104], &(100 * SCALE as u128).to_le_bytes());
    assert_eq!(&bytes[104..], &(7 * SCALE as u128).to_le_bytes());
    assert!(Register::decode(s.layout, 4, &bytes).is_err());
    assert!(Register::decode(scope(1).layout, 3, &bytes).is_err());
    for end in 0..bytes.len() {
        assert!(Register::decode(s.layout, 3, &bytes[..end]).is_err());
        assert!(r.encode(&mut bytes[..end]).is_err());
    }
    for at in [0, 8, 12, 14, 32, 40, 48, 80] {
        let mut changed = bytes;
        changed[at] = 255;
        assert!(Register::decode(s.layout, 3, &changed).is_err());
    }
}
