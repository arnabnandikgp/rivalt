//! Signed, local-only quote-atom oracle. Both publication clocks come from the runtime.
use anchor_lang::prelude::*;

declare_id!("AWqbTy4VD8rjA7YbinnbfxhcnvfrnmuscG1pNixtpUwJ");

#[account(borsh)]
#[derive(InitSpace)]
pub struct LocalMark {
    pub version: u8,
    pub bump: u8,
    pub authority: Address,
    pub market: u32,
    pub sequence: u64,
    /// Signed accounting subatoms per base lot, as configured for this test market.
    pub price: i128,
    pub confidence: u128,
    pub slot: u64,
    pub time: i64,
}

#[derive(Accounts)]
#[instruction(market:u32)]
pub struct Initialize {
    #[account(mut)]
    pub authority: Signer,
    #[account(init,payer=authority,space=8+LocalMark::INIT_SPACE,seeds=[b"mark",authority.address().as_ref(),&market.to_le_bytes()],bump)]
    pub feed: BorshAccount<LocalMark>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct Publish {
    pub authority: Signer,
    #[account(mut,seeds=[b"mark",authority.address().as_ref(),&feed.market.to_le_bytes()],bump=feed.bump,
        has_one=authority,constraint=feed.version==1 @ Fault::Stale)]
    pub feed: BorshAccount<LocalMark>,
}

// Anchor RC2's dispatch symbol is exported even with no-entrypoint.
#[cfg(not(feature = "state-only"))]
#[program]
pub mod rivalt_v03_test_oracle {
    use super::*;
    pub fn initialize(ctx: &mut Context<Initialize>, market: u32) -> Result<()> {
        require!(
            cfg!(feature = "local-marks") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        let f = &mut ctx.accounts.feed;
        f.version = 1;
        f.bump = ctx.bumps.feed;
        f.authority = *ctx.accounts.authority.address();
        f.market = market;
        Ok(())
    }

    pub fn publish(
        ctx: &mut Context<Publish>,
        expected: u64,
        price: i128,
        confidence: u128,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-marks") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        let clock = Clock::get()?;
        let f = &mut ctx.accounts.feed;
        require!(
            f.sequence == expected && clock.slot >= f.slot && clock.unix_timestamp >= f.time,
            Fault::Stale
        );
        f.sequence = f.sequence.checked_add(1).ok_or(Fault::Stale)?;
        f.price = price;
        f.confidence = confidence;
        f.slot = clock.slot;
        f.time = clock.unix_timestamp;
        Ok(())
    }
}

#[error_code]
pub enum Fault {
    Profile,
    Stale,
}
