//! A market always has four disjoint pending balances. The sweep authenticates the entire set.
use super::*;

pub const FEE_COUNTER_COUNT: u8 = 4;

#[account(borsh)]
#[derive(InitSpace)]
pub struct FeeCounter {
    pub version: u8,
    pub bump: u8,
    pub shard: u8,
    pub market: Address,
    pub pending_atoms: u64,
    pub pending_fills: u64,
}

#[derive(Accounts)]
#[instruction(shard: u8)]
pub struct InitializeFeeCounter {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=payer,space=8+FeeCounter::INIT_SPACE,seeds=[b"fee_counter",market.address().as_ref(),&[shard]],bump)]
    pub counter: BorshAccount<FeeCounter>,
    pub system_program: Program<System>,
}

pub(crate) fn open(ctx: &mut Context<InitializeFeeCounter>, shard: u8) -> Result<()> {
    require!(shard < FEE_COUNTER_COUNT, Fault::Capacity);
    let a = &mut ctx.accounts.counter;
    a.version = VERSION;
    a.bump = ctx.bumps.counter;
    a.market = *ctx.accounts.market.address();
    a.shard = shard;
    Ok(())
}

impl FeeCounter {
    fn validate(&self, market: Address, shard: u8, bump: u8) -> Result<()> {
        require!(
            self.version == VERSION
                && self.market == market
                && self.shard == shard
                && self.bump == bump
                && self.pending_fills <= self.pending_atoms
                && (self.pending_fills == 0) == (self.pending_atoms == 0),
            Fault::Backing
        );
        Ok(())
    }
    pub(crate) fn credit(&mut self, financial: Address, atoms: u64) -> Result<()> {
        require!(
            self.shard == financial.as_ref()[0] % FEE_COUNTER_COUNT && atoms > 0,
            Fault::Backing
        );
        self.pending_atoms = self
            .pending_atoms
            .checked_add(atoms)
            .filter(|v| *v <= MAX_ATOMS)
            .ok_or(Fault::Backing)?;
        advance(&mut self.pending_fills)
    }
}

/// A market can begin trading only after every pending-fee counter exists.
pub(crate) fn verify_namespace(ctx: &mut Context<ActivateMarket>) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    let market = *ctx.accounts.market.address();
    for slot in 0..FEE_COUNTER_COUNT {
        let (address, bump) =
            find_program_address(&[b"fee_counter", market.as_ref(), &[slot]], &ID);
        let index = accounts.witness(address, Fault::Backing)?;
        let counter: FeeCounter = accounts.read(index)?;
        counter.validate(market, slot, bump)?;
    }
    accounts.finish()
}

pub(crate) fn fold(ctx: &mut Context<SweepFees>) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    require!(
        accounts.views.len() == usize::from(FEE_COUNTER_COUNT),
        Fault::Backing
    );
    let market = *ctx.accounts.market.address();
    let mut atoms = 0u64;
    for shard in 0..FEE_COUNTER_COUNT {
        let (address, bump) =
            find_program_address(&[b"fee_counter", market.as_ref(), &[shard]], &ID);
        let idx = accounts.lookup(address, true, Fault::Backing)?;
        let mut a: FeeCounter = accounts.read(idx)?;
        a.validate(market, shard, bump)?;
        if a.pending_atoms != 0 {
            atoms = atoms
                .checked_add(a.pending_atoms)
                .ok_or(Fault::Arithmetic)?;
            a.pending_atoms = 0;
            a.pending_fills = 0;
            accounts.write(idx, &a)?;
        }
    }
    accounts.finish()?;
    let a = &mut ctx.accounts;
    let previous_carry = a.fees.insurance_carry;
    let previous_protocol = a.fees.protocol_atoms;
    let previous_insurance = a.fees.insurance_atoms;
    if atoms > 0 {
        a.fees.post_components(&mut a.ledger, atoms)?;
    }
    emit!(FeeCountersFolded {
        schema: VERSION,
        market: a.market.id,
        domain: *a.domain.address(),
        atoms,
        previous_carry,
        carry: a.fees.insurance_carry,
        posted_protocol: a.fees.protocol_atoms - previous_protocol,
        posted_insurance: a.fees.insurance_atoms - previous_insurance,
    });
    Ok(())
}

#[event]
pub struct FeeCountersFolded {
    pub schema: u8,
    pub market: u32,
    pub domain: Address,
    pub atoms: u64,
    pub previous_carry: u8,
    pub carry: u8,
    pub posted_protocol: u64,
    pub posted_insurance: u64,
}
