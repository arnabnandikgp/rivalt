//! Checked whole-atom batch allocation with exact ownership of every escrow numerator.
use borsh::{BorshDeserialize, BorshSerialize};
use pinocchio::error::ProgramError;

pub type Result<T> = core::result::Result<T, ProgramError>;
pub const BAD: ProgramError = ProgramError::InvalidArgument;
// Experimental bounds keep the largest product (cash × supply²) below 2^120.
pub const LIMIT: u64 = 1 << 40;
pub const MEMBERS: usize = 4;
pub type Key = [u8; 32];

#[derive(Clone, Copy, Debug, Default, PartialEq, BorshSerialize, BorshDeserialize)]
pub struct Member {
    pub owner: Key,
    pub shares: u64,
    pub deposit: u64,
    pub min_mint: u64,
    pub exit: u64,
    pub deadline: u64,
    pub early: u64,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Book(pub [Member; MEMBERS]);

impl Book {
    pub fn supply(&self) -> Result<u64> {
        bounded_sum(self.0.iter().map(|m| m.shares))
    }
    pub fn queued(&self) -> Result<u64> {
        bounded_sum(self.0.iter().map(|m| m.exit))
    }
    pub fn pending(&self) -> Result<u64> {
        bounded_sum(self.0.iter().map(|m| m.deposit))
    }
    pub fn request(&mut self, i: usize, units: u64, slot: u64, bps: u16, wait: u64) -> Result<()> {
        let supply = self.supply()?;
        let m = self.0.get_mut(i).ok_or(BAD)?;
        if units == 0
            || units > m.shares
            || m.exit != 0
            || !(1..=10_000).contains(&bps)
            || wait == 0
        {
            return Err(BAD);
        }
        m.deadline = slot.checked_add(wait).ok_or(BAD)?;
        m.early = (u128::from(supply) * u128::from(bps)).div_ceil(10_000) as u64;
        m.exit = units;
        Ok(())
    }
    pub fn eligible(&self, slot: u64) -> Result<bool> {
        let queued = self.queued()?;
        Ok(self
            .0
            .iter()
            .any(|m| m.exit > 0 && (queued >= m.early || slot >= m.deadline)))
    }
}

fn bounded_sum(it: impl Iterator<Item = u64>) -> Result<u64> {
    let sum = it.map(u128::from).sum::<u128>();
    if sum > LIMIT.into() {
        return Err(BAD);
    }
    Ok(sum as u64)
}

#[derive(Clone, Debug, PartialEq)]
pub struct Batch {
    pub book: Book,
    pub reserve: u64,
    pub denominator: u128,
    pub rights: [u128; MEMBERS],
    pub subscriptions: u64,
}

// nav and available exclude all pending deposits, existing redemption escrows and donations.
// Calling code authenticates these inputs and requires a clean valuation generation.
pub fn settle(book: &Book, nav: u64, available: u64, retiring: bool) -> Result<Batch> {
    let supply = book.supply()?;
    let exit = book.queued()?;
    let pending = book.pending()?;
    if nav > LIMIT
        || available > nav
        || (supply == 0 && nav != 0)
        || (supply != 0 && nav == 0)
        || (retiring && (exit != supply || pending != 0))
        || (exit == 0 && pending == 0)
        || book.0.iter().any(|m| m.exit > m.shares)
    {
        return Err(BAD);
    }
    let s = u128::from(supply.max(1));
    let left = supply - exit;
    let weight = u128::from(left.max(1));
    let numerator = u128::from(nav) * u128::from(exit);
    let reserve = numerator.div_ceil(s) as u64;
    if reserve > available {
        return Err(ProgramError::InsufficientFunds);
    }
    // At most one atom of rounding collateral also belongs in escrow. Attribute
    // that exact change to continuing holders in proportion to their retained shares.
    let change = u128::from(reserve) * s - numerator;
    let den = s * weight;
    let mut out = Batch {
        book: book.clone(),
        reserve,
        denominator: den,
        rights: [0; MEMBERS],
        subscriptions: 0,
    };
    let remaining_nav = nav - reserve;
    for (i, member) in out.book.0.iter_mut().enumerate() {
        let retained = member.shares - member.exit;
        out.rights[i] =
            u128::from(nav) * u128::from(member.exit) * weight + change * u128::from(retained);
        // If the last active atom moved to escrow all its value now belongs to
        // the old owners there. Retire the resulting zero-value share units.
        member.shares = if remaining_nav == 0 { 0 } else { retained };
        member.exit = 0;
        member.deadline = 0;
        member.early = 0;
        let minted = if left == 0 || remaining_nav == 0 {
            member.deposit
        } else if remaining_nav != 0 {
            u64::try_from(u128::from(member.deposit) * u128::from(left) / u128::from(remaining_nav))
                .map_err(|_| BAD)?
        } else {
            0
        };
        if minted > 0 && minted >= member.min_mint {
            member.shares = member.shares.checked_add(minted).ok_or(BAD)?;
            out.subscriptions += member.deposit;
            member.deposit = 0;
            member.min_mint = 0;
        }
    }
    if out.rights.iter().sum::<u128>() != u128::from(reserve) * den {
        return Err(BAD);
    }
    out.book.supply()?;
    if remaining_nav + out.subscriptions > LIMIT || (exit == 0 && out.subscriptions == 0) {
        return Err(BAD);
    }
    Ok(out)
}
