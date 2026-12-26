//! Resumable comparison path. All input identities, versions, dense ordinals
//! and contributions must come from canonical accounts in one consistent read.
//! These values are bookkeeping, never a keeper-supplied certificate.
use super::{Contribution, Layout, Totals};
use crate::{Error, Result};

/// Host plan bound. An adapter can choose fewer records for its transaction.
pub const PAGE_LIMIT: usize = 16;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Scope {
    pub layout: Layout,
    pub epoch: u64,
    pub policy: u64,
}

/// The directory revision advances on any change to membership or the
/// projection being scanned, even if the aggregate happens to be unchanged.
/// A recreated directory requires a new incarnation.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Directory {
    pub layout: Layout,
    pub shard: u16,
    pub incarnation: u64,
    pub revision: u64,
    pub members: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Member {
    pub shard: u16,
    pub ordinal: u64,
    pub value: Contribution,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Scan {
    scope: Scope,
    directory: Directory,
    cursor: u64,
    totals: Totals,
}

impl Scan {
    pub fn start(scope: Scope, directory: Directory) -> Result<Self> {
        scope.layout.validate()?;
        if scope.layout != directory.layout
            || directory.shard >= scope.layout.shards
            || scope.epoch == 0
            || scope.policy == 0
            || directory.incarnation == 0
            || directory.revision == 0
        {
            return Err(Error::Bounds);
        }
        Ok(Self {
            scope,
            directory,
            cursor: 0,
            totals: Totals::default(),
        })
    }

    pub fn cursor(&self) -> u64 {
        self.cursor
    }

    fn current(&self, scope: Scope, directory: Directory) -> Result<()> {
        if self.scope != scope || self.directory != directory {
            return Err(Error::Restricted);
        }
        Ok(())
    }

    pub(super) fn complete(&self, scope: Scope, directory: Directory) -> Result<Totals> {
        self.current(scope, directory)?;
        if self.cursor != directory.members {
            return Err(Error::IncompletePortfolio);
        }
        Ok(self.totals)
    }

    /// Plan an entire page by value. A failed last member cannot partly advance
    /// a cursor. The adapter binds each ordinal to its live canonical record.
    pub fn advance(mut self, scope: Scope, directory: Directory, page: &[Member]) -> Result<Self> {
        self.current(scope, directory)?;
        if page.is_empty() || page.len() > PAGE_LIMIT {
            return Err(Error::Bounds);
        }
        for member in page {
            if member.shard != directory.shard
                || member.ordinal != self.cursor
                || self.cursor >= directory.members
            {
                return Err(Error::IncompletePortfolio);
            }
            self.totals = self.totals.replace(Totals::ZERO, member.value.0)?;
            self.cursor += 1; // strictly below the u64 member count before increment
        }
        Ok(self)
    }
}

/// Re-read all current directories together. A change after the last page
/// invalidates that shard as well. No market-wide cached readiness flag.
pub fn finish(scope: Scope, directories: &[Directory], scans: &[Scan]) -> Result<Totals> {
    scope.layout.validate()?;
    if directories.len() != usize::from(scope.layout.shards) || scans.len() != directories.len() {
        return Err(Error::IncompletePortfolio);
    }
    let mut total = Totals::default();
    for (i, (directory, scan)) in directories.iter().zip(scans).enumerate() {
        if usize::from(directory.shard) != i {
            return Err(Error::IncompletePortfolio);
        }
        total = total.replace(Totals::ZERO, scan.complete(scope, *directory)?)?;
    }
    Ok(total)
}
