//! Local shadow register. Read only from the matching program-owned PDA.
use super::{Layout, Register, Totals};
use crate::{Error, Result};

impl Register {
    pub const LEN: usize = 120;

    pub fn encode(self, bytes: &mut [u8]) -> Result<()> {
        if bytes.len() != Self::LEN {
            return Err(Error::Bounds);
        }
        let d = self.directory;
        let t = self.shard.totals;
        bytes[..8].copy_from_slice(b"RIVLREG1");
        bytes[8..12].copy_from_slice(&d.layout.market.to_le_bytes());
        bytes[12..14].copy_from_slice(&d.layout.shards.to_le_bytes());
        bytes[14..16].copy_from_slice(&d.shard.to_le_bytes());
        for (chunk, value) in bytes[16..88].chunks_exact_mut(8).zip([
            d.incarnation,
            d.revision,
            d.members,
            self.shard.sequence,
            t.open,
            t.encumbered,
            t.cross,
            t.fractional,
            t.receipts,
        ]) {
            chunk.copy_from_slice(&value.to_le_bytes());
        }
        bytes[88..104].copy_from_slice(&t.credit_units.to_le_bytes());
        bytes[104..120].copy_from_slice(&t.debt_units.to_le_bytes());
        Ok(())
    }

    pub fn decode(layout: Layout, shard: u16, bytes: &[u8]) -> Result<Self> {
        if bytes.len() != Self::LEN
            || &bytes[..8] != b"RIVLREG1"
            || bytes[8..12] != layout.market.to_le_bytes()
            || bytes[12..14] != layout.shards.to_le_bytes()
            || bytes[14..16] != shard.to_le_bytes()
        {
            return Err(Error::Bounds);
        }
        let word = |i: usize| u64::from_le_bytes(bytes[i..i + 8].try_into().unwrap());
        let mut state = Self::new(layout, shard, word(16))?;
        state.directory.revision = word(24);
        state.directory.members = word(32);
        state.shard.sequence = word(40);
        let t = Totals {
            open: word(48),
            encumbered: word(56),
            cross: word(64),
            fractional: word(72),
            receipts: word(80),
            credit_units: u128::from_le_bytes(bytes[88..104].try_into().unwrap()),
            debt_units: u128::from_le_bytes(bytes[104..120].try_into().unwrap()),
        };
        let members = state.directory.members;
        if state.shard.sequence >= state.directory.revision
            || members > state.shard.sequence
            || (members == 0) != (t == Totals::ZERO)
            || t.receipts > members
            || t.open.max(t.encumbered).max(t.cross).max(t.fractional) > members - t.receipts
        {
            return Err(Error::Bounds);
        }
        state.shard.totals = t;
        Ok(state)
    }
}
