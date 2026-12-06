//! Local research executable only. The four PDAs form a fixed, complete market namespace.
use super::*;

pub const ACCRUAL_SHARDS: u8 = 4;

#[account(borsh)]
#[derive(InitSpace)]
pub struct LocalAccrual {
    pub version: u8,
    pub bump: u8,
    pub shard: u8,
    pub market: Address,
    pub atoms: u64,
    pub fills: u64,
}

#[derive(Accounts)]
#[instruction(shard: u8)]
pub struct OpenAccrual {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=payer,space=8+LocalAccrual::INIT_SPACE,seeds=[b"r03_fee",market.address().as_ref(),&[shard]],bump)]
    pub accrual: BorshAccount<LocalAccrual>,
    pub system_program: Program<System>,
}

pub(crate) fn open(ctx: &mut Context<OpenAccrual>, shard: u8) -> Result<()> {
    require!(shard < ACCRUAL_SHARDS, Fault::Capacity);
    let a = &mut ctx.accounts.accrual;
    a.version = VERSION;
    a.bump = ctx.bumps.accrual;
    a.market = *ctx.accounts.market.address();
    a.shard = shard;
    Ok(())
}

impl LocalAccrual {
    pub(crate) fn credit(&mut self, financial: Address, atoms: u64) -> Result<()> {
        require!(
            self.shard == financial.as_ref()[0] % ACCRUAL_SHARDS && atoms > 0,
            Fault::Backing
        );
        self.atoms = self
            .atoms
            .checked_add(atoms)
            .filter(|v| *v <= MAX_ATOMS)
            .ok_or(Fault::Backing)?;
        advance(&mut self.fills)
    }
}

/// Mandatory inside the permissionless insurance sweep, in the same transaction as the SPL transfer.
pub(crate) fn fold(ctx: &mut Context<SweepFees>) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    require!(
        accounts.views.len() == usize::from(ACCRUAL_SHARDS),
        Fault::Backing
    );
    let market = *ctx.accounts.market.address();
    let mut atoms = 0u64;
    for shard in 0..ACCRUAL_SHARDS {
        let (address, bump) = find_program_address(&[b"r03_fee", market.as_ref(), &[shard]], &ID);
        let idx = accounts.lookup(address, true, Fault::Backing)?;
        let mut a: LocalAccrual = accounts.read(idx)?;
        require!(
            a.version == VERSION
                && a.market == market
                && a.shard == shard
                && a.bump == bump
                && a.fills <= a.atoms
                && (a.fills == 0) == (a.atoms == 0),
            Fault::Backing
        );
        if a.atoms != 0 {
            atoms = atoms.checked_add(a.atoms).ok_or(Fault::Arithmetic)?;
            a.atoms = 0;
            a.fills = 0;
            accounts.write(idx, &a)?;
        }
    }
    accounts.finish()?;
    if atoms > 0 {
        let a = &mut ctx.accounts;
        a.fees.post_components(&mut a.ledger, atoms)?;
        // The physical sweep advances both account revisions once after the transfer.
    }
    Ok(())
}
