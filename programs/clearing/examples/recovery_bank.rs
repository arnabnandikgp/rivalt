//! Replay complete *local test* images in increasing finalized slot order.
//! A comparison of two computations over the same input cannot prove coverage.
use ::rivalt_v03_clearing::{
    recovery::{Image, Projection, Reader},
    Domain, Isolated, LiquidationReceipt, LiquidationSettlement, Margin, MarketRiskEntry,
    SettlementShard, ID, VERSION,
};
use anchor_lang::{
    prelude::{find_program_address, Address, Discriminator, Space},
    AccountDeserialize,
};
use rivalt_v03_core::obligations::{
    live::{observe, OrderedScan, Register},
    scan::{Scope, PAGE_LIMIT},
    Layout,
};
use std::{collections::BTreeMap, env, fs};

type Accounts = BTreeMap<Address, Vec<u8>>;
type Book = BTreeMap<Address, Projection>;

fn hex(input: &str) -> Vec<u8> {
    assert!(input.is_ascii() && input.len() % 2 == 0);
    (0..input.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&input[i..i + 2], 16).expect("expected hex"))
        .collect()
}

fn address(input: &str) -> Address {
    let bytes: [u8; 32] = hex(input).try_into().expect("expected a public key");
    Address::from(bytes)
}

fn read_bank(input: &str) -> (Address, u32, u64, Accounts) {
    let mut lines = input.lines();
    let header = lines.next().unwrap().split_whitespace().collect::<Vec<_>>();
    assert_eq!(header.len(), 3);
    let mut accounts = Accounts::new();
    for line in lines {
        let row = line.split_whitespace().collect::<Vec<_>>();
        assert_eq!(row.len(), 4);
        assert_eq!(address(row[1]), ID);
        assert_eq!(row[2], "0");
        let data = hex(row[3]);
        assert!(data.len() >= 8);
        assert!(
            accounts.insert(address(row[0]), data).is_none(),
            "duplicate key"
        );
    }
    (
        address(header[0]),
        header[1].parse().unwrap(),
        header[2].parse().unwrap(),
        accounts,
    )
}

fn pda(seeds: &[&[u8]]) -> Address {
    find_program_address(seeds, &ID).0
}

fn decode<T: AccountDeserialize + Space>(bytes: &[u8]) -> T {
    assert_eq!(bytes.len(), 8 + T::INIT_SPACE);
    T::try_deserialize(&mut &bytes[..]).expect("unified account")
}

fn project(accounts: &Accounts, domain: Address, market: u32) -> (Layout, Book) {
    let image = |key| Image {
        address: key,
        owner: ID,
        executable: false,
        data: &accounts[&key],
    };
    let reader = Reader::new(
        domain,
        market,
        image(pda(&[b"risk_layout", &market.to_le_bytes()])),
    )
    .unwrap();
    let mut book = Book::new();
    let mut children = BTreeMap::<Address, usize>::new();
    for (&key, data) in accounts {
        let entry = if data.starts_with(Isolated::DISCRIMINATOR) {
            let p: Isolated = decode(data);
            let root: Margin = decode(&accounts[&p.margin]);
            assert_eq!(root.mode, 0);
            if p.closed == 0 {
                *children.entry(p.margin).or_default() += 1;
            }
            if p.core.market != market {
                continue;
            }
            reader.isolated(image(p.margin), image(key))
        } else if data.starts_with(Margin::DISCRIMINATOR) {
            let m: Margin = decode(data);
            if m.domain != domain || m.mode != 1 || !m.slots.iter().any(|s| s.market == market) {
                continue;
            }
            reader.cross(image(key))
        } else if data.starts_with(LiquidationReceipt::DISCRIMINATOR) {
            let r: LiquidationReceipt = decode(data);
            if r.market != market {
                continue;
            }
            reader.receipt(image(key), image(pda(&[b"receipt_settle", key.as_ref()])))
        } else {
            if data.starts_with(LiquidationSettlement::DISCRIMINATOR) {
                let p: LiquidationSettlement = decode(data);
                assert_eq!(key, pda(&[b"receipt_settle", p.receipt.as_ref()]));
                let _: LiquidationReceipt = decode(&accounts[&p.receipt]);
            }
            continue;
        }
        .expect("invalid contribution");
        book.insert(key, entry);
    }
    for (&key, data) in accounts {
        if data.starts_with(Margin::DISCRIMINATOR) {
            let m: Margin = decode(data);
            if m.domain == domain && m.mode == 0 {
                assert_eq!(
                    usize::from(m.children),
                    children.get(&key).copied().unwrap_or_default()
                );
            }
        }
    }
    (reader.layout(), book)
}

struct Replay {
    domain: Address,
    layout: Layout,
    slot: u64,
    rows: Book,
    shards: Vec<Register>,
}

impl Replay {
    fn new(domain: Address, layout: Layout) -> Self {
        Self {
            domain,
            layout,
            slot: 0,
            rows: Book::new(),
            shards: (0..layout.shards)
                .map(|i| Register::new(layout, i, 1).unwrap())
                .collect(),
        }
    }
    fn step(
        &mut self,
        slot: u64,
        rows: Book,
        risk: MarketRiskEntry,
        pool: SettlementShard,
        shadow: &[Register],
    ) {
        assert!(slot > self.slot);
        // The unified schema keeps retired positions and finalized receipts.
        // A disappearing address is not a verified release.
        assert!(self.rows.keys().all(|k| rows.contains_key(k)));
        let mut changed = 0;
        let mut members = vec![Vec::new(); self.shards.len()];
        for (&key, entry) in &rows {
            let i = usize::from(entry.shard);
            let old = self.rows.get(&key).map(Projection::record);
            let after = entry.record();
            let prior = self.shards[i];
            self.shards[i] = prior.replace(prior.directory(), old, after).unwrap();
            changed += usize::from(self.shards[i] != prior);
            if after.live() {
                members[i].push(after);
            }
        }
        let total = observe(self.layout, &self.shards, None).unwrap();
        let live: u64 = self.shards.iter().map(|r| r.directory().members).sum();
        let mut revision = 0;
        if !shadow.is_empty() {
            assert_eq!(observe(self.layout, shadow, None).unwrap(), total);
            for (actual, projected) in shadow.iter().zip(&self.shards) {
                let d = actual.directory();
                assert_eq!(d.incarnation, 1);
                assert_eq!(d.members, projected.directory().members);
                assert_eq!(actual.totals(), projected.totals(), "shard {}", d.shard);
                revision += d.revision;
            }
        }
        if risk.default_epoch > 0 {
            let scope = Scope {
                layout: self.layout,
                epoch: risk.default_epoch,
                policy: risk.risk_policy_version,
            };
            let mut scans = Vec::new();
            for (register, bucket) in self.shards.iter().zip(members) {
                let mut scan = OrderedScan::start(scope, *register).unwrap();
                for chunk in bucket.chunks(PAGE_LIMIT) {
                    scan = scan.advance(scope, *register, chunk).unwrap();
                }
                scans.push(scan);
            }
            assert_eq!(
                total,
                observe(self.layout, &self.shards, Some((scope, &scans))).unwrap()
            );
        }
        println!("observed_only slot={slot} market={} epoch={} policy={} status={} members={} live={live} shadow_revision_sum={revision} changed={changed} open={} encumbered={} cross={} fractional={} receipts={} credit_units={} debt_units={} pool_units={} dust_units={} compared={}",
            self.layout.market,risk.default_epoch,risk.risk_policy_version,risk.settlement_status,rows.len(),
            total.open,total.encumbered,total.cross,total.fractional,total.receipts,total.credit_units,total.debt_units,
            pool.pool_subatoms,pool.dust_subatoms,risk.default_epoch>0);
        self.rows = rows;
        self.slot = slot;
    }
}

fn main() {
    let mut replay = None;
    let mut files = env::args_os().skip(1).peekable();
    let check_shadow = files.next_if(|v| v == "--shadow").is_some();
    for file in files {
        let (domain, market, slot, accounts) = read_bank(&fs::read_to_string(file).unwrap());
        let (layout, rows) = project(&accounts, domain, market);
        let d: Domain = decode(&accounts[&domain]);
        assert_eq!(d.version, VERSION);
        assert_eq!(domain, pda(&[b"domain", &d.id.to_le_bytes()]));
        let mid = market.to_le_bytes();
        let risk: MarketRiskEntry =
            decode(&accounts[&pda(&[b"risk_snap", &d.id.to_le_bytes(), &mid])]);
        assert_eq!(
            (risk.version, risk.domain, risk.market_id, risk.market),
            (VERSION, domain, market, pda(&[b"market", &mid]))
        );
        let pool: SettlementShard =
            decode(&accounts[&pda(&[b"settle", &mid, &0u16.to_le_bytes()])]);
        assert_eq!(
            (pool.version, pool.domain, pool.market, pool.shard),
            (VERSION, domain, market, 0)
        );
        let replay = replay.get_or_insert_with(|| Replay::new(domain, layout));
        assert_eq!((replay.domain, replay.layout), (domain, layout));
        let mut shadow = Vec::new();
        if check_shadow {
            for shard in 0..layout.shards {
                let key = pda(&[b"recovery_shadow", &mid, &shard.to_le_bytes()]);
                shadow.push(Register::decode(layout, shard, &accounts[&key]).unwrap());
            }
        }
        replay.step(slot, rows, risk, pool, &shadow);
    }
    assert!(
        replay.is_some(),
        "supply one or more finalized local snapshots"
    );
}
