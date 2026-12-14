//! Closed cohort. Each incoming whole atom creates exactly supply funded numerators.
//! New contributions stop before the first trade. Pending historical proceeds keep the same owners.
use borsh::{BorshDeserialize, BorshSerialize};
use rivalt_vault_common::epoch::{Key, Result, BAD, LIMIT, MEMBERS};

#[derive(Default, Copy, Clone, BorshSerialize, BorshDeserialize)]
pub struct Investor {
    pub owner: Key,
    pub stake: u64,
    pub credit: u128,
}
#[derive(Default, BorshSerialize, BorshDeserialize)]
pub struct Book {
    pub investors: [Investor; MEMBERS],
    pub supply: u64,
    pub escrow: u64,
}
impl Book {
    fn index(&self, owner: Key) -> Result<usize> {
        self.investors
            .iter()
            .position(|i| i.owner == owner && i.stake != 0)
            .ok_or(BAD)
    }
    pub fn subscribe(&mut self, owner: Key, atoms: u64) -> Result<()> {
        let supply = self
            .supply
            .checked_add(atoms)
            .filter(|n| *n <= LIMIT)
            .ok_or(BAD)?;
        if atoms == 0 {
            return Err(BAD);
        }
        let i = self
            .index(owner)
            .ok()
            .or_else(|| self.investors.iter().position(|i| i.stake == 0))
            .ok_or(BAD)?;
        self.investors[i].owner = owner;
        self.investors[i].stake += atoms;
        self.supply = supply;
        Ok(())
    }
    pub fn cancel(&mut self, owner: Key) -> Result<u64> {
        let i = self.index(owner)?;
        let n = self.investors[i].stake;
        self.supply -= n;
        self.investors[i] = Investor::default();
        Ok(n)
    }
    pub fn distribute(&mut self, atoms: u64) -> Result<()> {
        let escrow = self
            .escrow
            .checked_add(atoms)
            .filter(|n| *n <= LIMIT)
            .ok_or(BAD)?;
        if atoms == 0 || self.supply == 0 {
            return Err(BAD);
        }
        for i in &mut self.investors {
            i.credit += u128::from(i.stake) * u128::from(atoms);
        }
        self.escrow = escrow;
        self.check()
    }
    pub fn claim(&mut self, owner: Key, atoms: u64) -> Result<()> {
        let i = self.index(owner)?;
        let cost = u128::from(atoms) * u128::from(self.supply);
        if atoms == 0 || self.investors[i].credit < cost {
            return Err(BAD);
        }
        self.investors[i].credit -= cost;
        self.escrow = self.escrow.checked_sub(atoms).ok_or(BAD)?;
        self.check()
    }
    pub fn assign(&mut self, owner: Key, recipient: Key, numerator: u128) -> Result<()> {
        let i = self.index(owner)?;
        let j = self.index(recipient)?;
        if i == j {
            return Err(BAD);
        }
        (self.investors[i].credit, self.investors[j].credit) =
            rivalt_vault_common::rights::transfer(
                self.investors[i].credit,
                self.investors[j].credit,
                numerator,
            )
            .ok_or(BAD)?;
        self.check()
    }
    fn check(&self) -> Result<()> {
        let claims = self
            .investors
            .iter()
            .map(|i| i.credit)
            .try_fold(0u128, u128::checked_add)
            .ok_or(BAD)?;
        if claims != u128::from(self.escrow) * u128::from(self.supply) {
            return Err(BAD);
        }
        Ok(())
    }
}
