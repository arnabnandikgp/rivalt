//! Stateful FV07A host adapter. Compare current-register decisions to a new
//! ordered scan at each step. No register or claim is taken from the expected output.
use rivalt_v03_core::{
    default::{MarketPolicy, SettlementStatus},
    obligations::{
        live::{observe, OrderedScan, Record, Register},
        payment::{plan, plan_current, Backing, BeneficiaryScan, Claim},
        scan::Scope,
        Contribution, Layout, SlotState,
    },
    risk::Snapshot,
    Position, SCALE,
};
use std::io::{self, BufRead};

struct Book {
    scope: Scope,
    backing: Backing,
    rows: Vec<Claim>,
    registers: Vec<Register>,
}

const UNIT: u128 = SCALE as u128;

impl Book {
    fn new(args: &[i128]) -> Self {
        let [count, fees, earmark, vault, slots @ ..] = args else {
            panic!("header")
        };
        let shards = u16::try_from(*count).unwrap();
        let layout = Layout { market: 1, shards };
        let scope = Scope {
            layout,
            epoch: 1,
            policy: 2,
        };
        let mut registers: Vec<_> = (0..shards)
            .map(|i| Register::new(layout, i, 1).unwrap())
            .collect();
        let mut rows = Vec::new();
        let mut active = 0u64;
        let mut pool = 0u64;
        assert_eq!(slots.len() % 3, 0);
        for (i, row) in slots.chunks_exact(3).enumerate() {
            let cash = u64::try_from(row[0]).unwrap();
            let state = SlotState {
                position: Position {
                    trading: row[1] * SCALE,
                    funding: row[2] * SCALE,
                    ..Position::default()
                },
                ..SlotState::default()
            };
            active += cash;
            pool += u64::try_from(row[1] + row[2]).unwrap();
            let index = i % registers.len();
            let mut address = [0; 32];
            address[..8].copy_from_slice(&(i as u64 + 1).to_be_bytes());
            let record = Record {
                address,
                market: 1,
                shard: index as u16,
                generation: 1 + i as u64,
                value: Contribution::slot(state).unwrap(),
            };
            let reg = &mut registers[index];
            *reg = reg.replace(reg.directory(), None, record).unwrap();
            rows.push(Claim {
                record,
                state,
                cash,
                requested: 0,
                minimum: 0,
            });
        }
        let backing = Backing {
            policy: MarketPolicy {
                market: 1,
                status: SettlementStatus::Pending,
                epoch: 1,
                revision: 2,
            },
            isolated_default: true,
            cross_holds: 0,
            dust_units: 0,
            insurance_refund_units: 0,
            unfinished_cases: 0,
            active_atoms: active,
            posted_fee_atoms: (*fees).try_into().unwrap(),
            vault_atoms: (*vault).try_into().unwrap(),
            pool_units: u128::from(pool) * UNIT,
            settlement_atoms: pool + u64::try_from(*earmark).unwrap(),
            other_settlement_units: u128::try_from(*earmark).unwrap() * UNIT,
        };
        Self {
            scope,
            backing,
            rows,
            registers,
        }
    }

    fn scan(&self, target: Record) -> (Vec<OrderedScan>, BeneficiaryScan) {
        let mut scans = Vec::new();
        let mut guard = BeneficiaryScan::start(
            self.scope,
            self.registers[usize::from(target.shard)],
            target.address,
        )
        .unwrap();
        for &reg in &self.registers {
            let mut bytes = [0; Register::LEN];
            reg.encode(&mut bytes).unwrap();
            let shard = reg.directory().shard;
            assert_eq!(
                Register::decode(self.scope.layout, shard, &bytes).unwrap(),
                reg
            );
            let mut scan = OrderedScan::start(self.scope, reg).unwrap();
            for member in self
                .rows
                .iter()
                .map(|c| c.record)
                .filter(|r| r.shard == shard && r.live())
            {
                scan = scan.advance(self.scope, reg, &[member]).unwrap();
                if shard == target.shard {
                    guard = guard.advance(self.scope, reg, &[member]).unwrap();
                }
            }
            scans.push(scan);
        }
        let total = observe(
            self.scope.layout,
            &self.registers,
            Some((self.scope, &scans)),
        )
        .unwrap();
        assert_eq!(total.flat_credit(), Some(self.backing.pool_units));
        (scans, guard)
    }

    fn pay(&mut self, index: usize, requested: u64, minimum: u64) {
        let claim = Claim {
            requested,
            minimum,
            ..self.rows[index]
        };
        let shard = usize::from(claim.record.shard);
        let snapshot = Snapshot {
            price: SCALE,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let before = self.backing;
        let (scans, guard) = self.scan(claim.record);
        let current = plan_current(self.scope, before, &self.registers, snapshot, claim);
        let full = plan(
            self.scope,
            before,
            &self.registers,
            &scans,
            guard,
            snapshot,
            claim,
        );
        let paid = match (current, full) {
            (Ok(p), Ok(q)) => {
                assert_eq!(p.transfer, q.transfer);
                assert_eq!(p.backing, q.backing);
                assert_eq!(p.member, q.member);
                assert_eq!(p.register, q.register);
                let t = p.transfer;
                let n = u64::try_from(t.paid).unwrap();
                assert!(n > 0 && n <= requested && n >= minimum);
                let delta = -i128::from(n) * SCALE;
                assert_eq!(
                    (t.journal.claims, t.journal.resources, t.journal.adjustment),
                    (delta, delta, 0)
                );
                let expected = Backing {
                    active_atoms: before.active_atoms + n,
                    settlement_atoms: before.settlement_atoms - n,
                    pool_units: before.pool_units - u128::from(n) * UNIT,
                    ..before
                };
                assert_eq!(p.backing, expected);
                assert_eq!(t.pool * SCALE, p.backing.pool_units as i128);
                assert_eq!(t.cash, i128::from(claim.cash + n));
                let state = SlotState {
                    position: t.position,
                    ..claim.state
                };
                assert_eq!(
                    p.member,
                    Record {
                        value: Contribution::slot(state).unwrap(),
                        ..claim.record
                    }
                );
                let mut directory = self.registers[shard].directory();
                directory.revision += 1;
                directory.members -= u64::from(!p.member.live());
                assert_eq!(p.register.directory(), directory);
                self.rows[index] = Claim {
                    cash: t.cash.try_into().unwrap(),
                    record: p.member,
                    state,
                    ..claim
                };
                self.registers[shard] = p.register;
                self.backing = p.backing;
                // Old scans must no longer agree with the committed directory revision.
                assert!(observe(
                    self.scope.layout,
                    &self.registers,
                    Some((self.scope, &scans))
                )
                .is_err());
                self.scan(p.member);
                n
            }
            (Err(_), Err(_)) => 0,
            _ => panic!("full and current planners disagree"),
        };
        let row = self.rows[index];
        let reg = self.registers[shard];
        let pos = row.state.position;
        assert_eq!((pos.q, pos.basis, pos.checkpoint), (0, 0, 0));
        println!(
            "{} {} {} {} {} {} {} {} {} {} {}",
            paid,
            row.cash,
            (pos.trading + pos.funding) / SCALE,
            self.backing.pool_units / UNIT,
            self.backing.active_atoms,
            self.backing.settlement_atoms,
            reg.totals().flat_credit().unwrap() / UNIT,
            reg.directory().members,
            pos.trading,
            pos.funding,
            reg.directory().revision
        );
    }
}

fn main() {
    let mut current = None;
    for line in io::stdin().lock().lines() {
        let row: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|n| n.parse().unwrap())
            .collect();
        match row[..] {
            [0, ref args @ ..] => current = Some(Book::new(args)),
            [1, i, r, m] => current.as_mut().unwrap().pay(
                i.try_into().unwrap(),
                r.try_into().unwrap(),
                m.try_into().unwrap(),
            ),
            _ => panic!("unknown command"),
        }
    }
}
