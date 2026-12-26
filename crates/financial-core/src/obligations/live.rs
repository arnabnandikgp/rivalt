//! Constant-space register of nonempty contributions. The clearing adapter
//! must derive the old and new record from the same canonical account in one
//! transaction. A caller-supplied record, count or list is never evidence.
mod codec;
use super::{
    scan::{Directory, Member, Scan, Scope, PAGE_LIMIT},
    Contribution, Layout, Shard, Totals,
};
use crate::{Error, Result};

#[derive(Clone, Copy, Debug, Eq)]
#[cfg_attr(not(kani), derive(PartialEq))]
pub struct Record {
    pub address: [u8; 32],
    pub market: u32,
    pub shard: u16,
    pub generation: u64,
    pub value: Contribution,
}

// Kani 0.68 lowers array equality to an unavailable memcmp. Keep the
// native implementation outside verification and compare every byte here.
#[cfg(any(kani, test))]
fn address_eq(a: &[u8; 32], b: &[u8; 32]) -> bool {
    for i in 0..32 {
        if a[i] != b[i] {
            return false;
        }
    }
    true
}

#[cfg(any(kani, test))]
fn record_eq(a: &Record, b: &Record) -> bool {
    address_eq(&a.address, &b.address)
        && a.market == b.market
        && a.shard == b.shard
        && a.generation == b.generation
        && a.value == b.value
}

#[cfg(kani)]
impl PartialEq for Record {
    fn eq(&self, other: &Self) -> bool {
        record_eq(self, other)
    }
}

#[cfg(all(test, not(kani)))]
#[test]
fn proof_equality_matches_native_record() {
    let a = Record {
        address: [0x55; 32],
        market: 1,
        shard: 0,
        generation: 2,
        value: Contribution::EMPTY,
    };
    for b in [
        a,
        Record { market: 2, ..a },
        Record { shard: 1, ..a },
        Record { generation: 3, ..a },
        Record {
            value: Contribution::RECEIPT,
            ..a
        },
    ] {
        assert_eq!(record_eq(&a, &b), a == b);
    }
    for i in 0..32 {
        for bit in 0..8 {
            let mut b = a;
            b.address[i] ^= 1 << bit;
            assert_eq!(record_eq(&a, &b), a == b);
        }
    }
}

impl Record {
    pub fn live(self) -> bool {
        self.value != Contribution::EMPTY
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Register {
    directory: Directory,
    shard: Shard,
}

impl Register {
    /// Only for a fresh, empty shard. Never reset a register in place.
    pub fn new(layout: Layout, shard: u16, incarnation: u64) -> Result<Self> {
        if incarnation == 0 {
            return Err(Error::Bounds);
        }
        Ok(Self {
            directory: Directory {
                layout,
                shard,
                incarnation,
                revision: 1,
                members: 0,
            },
            shard: Shard::empty(layout, shard)?,
        })
    }

    pub fn directory(self) -> Directory {
        self.directory
    }

    /// Compare a single register with an independent projection. A change in
    /// another shard must never offset a discrepancy in this one.
    pub fn totals(&self) -> Totals {
        self.shard.totals
    }

    fn validate(&self, r: Record) -> Result<()> {
        if r.market != self.directory.layout.market
            || r.shard != self.directory.shard
            || r.generation == 0
        {
            return Err(Error::IncompletePortfolio);
        }
        Ok(())
    }

    /// None means a newly allocated identity. A retirement supplies a real
    /// clear post-image. Dropping an account from a list cannot retire it.
    pub fn replace(
        mut self,
        expected: Directory,
        before: Option<Record>,
        after: Record,
    ) -> Result<Self> {
        if self.directory != expected {
            return Err(Error::Restricted);
        }
        self.validate(after)?;
        if let Some(old) = before {
            self.validate(old)?;
            #[cfg(not(kani))]
            let different = old.address != after.address;
            #[cfg(kani)]
            let different = !address_eq(&old.address, &after.address);
            if different || old.generation > after.generation {
                return Err(Error::IncompletePortfolio);
            }
        }
        let was_live = before.is_some_and(Record::live);
        if before == Some(after) || (!was_live && !after.live()) {
            return Ok(self);
        }
        // A generation change on a live slot must invalidate work even if
        // every amount is identical. Do not use the aggregate sequence here.
        self.directory.revision = expected.revision.checked_add(1).ok_or(Error::Arithmetic)?;
        self.directory.members = expected
            .members
            .checked_sub(u64::from(was_live))
            .and_then(|v| v.checked_add(u64::from(after.live())))
            .ok_or(Error::Arithmetic)?;
        let old = before.map_or(Contribution::EMPTY, |r| r.value);
        self.shard = self
            .shard
            .replace(self.shard.sequence(), old, after.value)?;
        Ok(self)
    }
}

/// A live record has exactly one canonical address in this market. Strict
/// byte order across page boundaries and the writer-maintained count remove
/// the need for an append-only registration list or keeper-supplied ordinals.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct OrderedScan {
    inner: Scan,
    last: Option<[u8; 32]>,
}

impl OrderedScan {
    pub fn start(scope: Scope, register: Register) -> Result<Self> {
        Ok(Self {
            inner: Scan::start(scope, register.directory)?,
            last: None,
        })
    }

    pub fn last(&self) -> Option<[u8; 32]> {
        self.last
    }

    pub fn advance(mut self, scope: Scope, register: Register, records: &[Record]) -> Result<Self> {
        if records.is_empty() || records.len() > PAGE_LIMIT {
            return Err(Error::Bounds);
        }
        for &record in records {
            register.validate(record)?;
            if !record.live() || self.last.is_some_and(|last| last >= record.address) {
                return Err(Error::IncompletePortfolio);
            }
            let member = Member {
                shard: record.shard,
                ordinal: self.inner.cursor(),
                value: record.value,
            };
            self.inner = self.inner.advance(scope, register.directory, &[member])?;
            self.last = Some(record.address);
        }
        Ok(self)
    }
}

/// Re-read all registers together. With scans, require equality per shard,
/// even if a mismatch in one would offset another at market level.
pub fn observe(
    layout: Layout,
    registers: &[Register],
    comparison: Option<(Scope, &[OrderedScan])>,
) -> Result<Totals> {
    layout.validate()?;
    if registers.len() != usize::from(layout.shards)
        || comparison.is_some_and(|(s, scans)| s.layout != layout || scans.len() != registers.len())
    {
        return Err(Error::IncompletePortfolio);
    }
    let mut total = Totals::ZERO;
    for (i, register) in registers.iter().enumerate() {
        let d = register.directory;
        if d.layout != layout || usize::from(d.shard) != i {
            return Err(Error::IncompletePortfolio);
        }
        if let Some((scope, scans)) = comparison {
            if scans[i].inner.complete(scope, d)? != register.shard.totals {
                return Err(Error::IncompletePortfolio);
            }
        }
        total = total.replace(Totals::ZERO, register.shard.totals)?;
    }
    Ok(total)
}

#[cfg(kani)]
#[kani::proof]
fn recovery_live_generation_never_reuses_a_revision() {
    let mut r = Register::new(
        Layout {
            market: 1,
            shards: 1,
        },
        0,
        1,
    )
    .unwrap();
    let record = Record {
        market: 1,
        shard: 0,
        generation: 1,
        address: [0; 32],
        value: Contribution::RECEIPT,
    };
    r = r.replace(r.directory(), None, record).unwrap();
    r.directory.revision = kani::any();
    let generation: u64 = kani::any();
    let new = Record {
        generation,
        ..record
    };
    let result = r.replace(r.directory(), Some(record), new);
    if generation == 0 || (generation > 1 && r.directory.revision == u64::MAX) {
        assert!(result.is_err());
    } else {
        let next = result.unwrap();
        assert_eq!(next.directory.members, 1);
        assert_eq!(
            next.directory.revision,
            r.directory.revision + u64::from(generation > 1)
        );
        assert_eq!(next.shard.sequence(), r.shard.sequence());
        assert_eq!(next.shard.totals.receipts, 1);
        kani::cover!(generation > 1);
    }
    kani::cover!(generation > 1 && r.directory.revision == u64::MAX);
}
