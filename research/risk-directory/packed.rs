//! Bounded, fresh-genesis research overlay. Every row covers 64 consecutive signed page IDs.
use super::*;
use anchor_lang::AnchorAccount;
#[cfg(feature = "directory-tree")]
use sokoban::{NodeAllocatorMap, RedBlackTree};

const ROWS: usize = 64;
#[cfg(feature = "directory-tree")]
type Body = RedBlackTree<u64, u64, ROWS>;
#[cfg(not(feature = "directory-tree"))]
type Body = [[u64; 2]; ROWS];

const START: usize = 40; // 34-byte directory header, then zero alignment padding
const _: () = assert!(8 + RiskDirectory::INIT_SPACE == 34);
pub(super) const SPACE: usize = START + core::mem::size_of::<Body>();

// Anchor authenticates the root PDA and creates the new tick PDA before entry.
// The original allocated field holds the active row count only in these overlays.
pub(super) fn insert(root: &mut BorshAccount<RiskDirectory>, biased: u64) -> Result<()> {
    let count = root.allocated as usize;
    let view = *root.account();
    // The RC2 Borsh header normally holds an exclusive borrow until exit.
    root.release_borrow()?;
    let inserted = update_body(view, biased, count);
    root.reacquire_guard_only()?;
    if inserted? {
        root.allocated += 1;
    }
    Ok(())
}

fn update_body(
    mut view: anchor_lang::prelude::AccountView,
    biased: u64,
    count: usize,
) -> Result<bool> {
    let mut bytes = view.try_borrow_mut()?;
    require!(bytes.len() == SPACE, Fault::RiskLayout);
    let rows: &mut Body =
        bytemuck::try_from_bytes_mut(&mut bytes[START..]).map_err(|_| Fault::RiskLayout)?;
    let prefix = biased >> 6;
    let bit = 1u64 << (biased & 63);
    require!(count <= ROWS, Fault::RiskLayout);
    #[cfg(feature = "directory-tree")]
    {
        require!(rows.len() == count, Fault::RiskLayout);
        if let Some(mask) = rows.get_mut(&prefix) {
            require!(*mask & bit == 0, Fault::RiskLayout);
            *mask |= bit;
            return Ok(false);
        }
        require!(count < ROWS, Fault::Capacity);
        if count == 0 {
            rows.initialize();
        }
        rows.insert(prefix, bit).ok_or(Fault::Capacity)?;
    }
    #[cfg(not(feature = "directory-tree"))]
    match rows[..count].binary_search_by_key(&prefix, |r| r[0]) {
        Ok(i) => {
            require!(rows[i][1] & bit == 0, Fault::RiskLayout);
            rows[i][1] |= bit;
            return Ok(false);
        }
        Err(i) => {
            require!(count < ROWS, Fault::Capacity);
            rows.copy_within(i..count, i + 1);
            rows[i] = [prefix, bit];
        }
    }
    Ok(true)
}
