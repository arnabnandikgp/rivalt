use super::*;
use anchor_spl::{
    mint::Mint,
    token::{Token, TokenAccount},
};

#[derive(Accounts)]
pub struct InitProtocol {
    #[account(mut,address=LOCAL_GOV @ Fault::Authority)]
    pub governance: Signer,
    #[account(init,payer=governance,space=8+Protocol::INIT_SPACE,seeds=[b"cfg"],bump)]
    pub protocol: BorshAccount<Protocol>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
#[instruction(id:u16)]
pub struct InitDomain {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(constraint=mint.decimals()==6 && mint.freeze_authority().is_none() @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    #[account(init,payer=governance,space=8+Domain::INIT_SPACE,seeds=[b"domain",&id.to_le_bytes()],bump)]
    pub domain: BorshAccount<Domain>,
    /// CHECK: canonical signing PDA for the physical shard.
    #[account(seeds=[b"vault_auth",&id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub vault_authority: UncheckedAccount,
    #[account(init,payer=governance,seeds=[b"vault",&id.to_le_bytes(),&0u16.to_le_bytes(),mint.address().as_ref()],bump,
        token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(init,payer=governance,space=8+CashLedger::INIT_SPACE,seeds=[b"cash",&id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub ledger: BorshAccount<CashLedger>,
    pub token_program: Program<Token>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
#[instruction(id:u32)]
pub struct ListMarket {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(mut,seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(init,payer=governance,space=8+Market::INIT_SPACE,seeds=[b"market",&id.to_le_bytes()],bump)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=governance,space=8+MarketState::INIT_SPACE,seeds=[b"mstate",&id.to_le_bytes()],bump)]
    pub market_state: BorshAccount<MarketState>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct GovernMarket {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
}

#[derive(Accounts)]
#[instruction(id:u32,mode:u8)]
pub struct CreateMargin {
    #[account(mut)]
    pub owner: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(init,payer=owner,space=8+Margin::INIT_SPACE,seeds=[b"margin",owner.address().as_ref(),&id.to_le_bytes()],bump)]
    pub margin: Box<BorshAccount<Margin>>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct OwnerMargin {
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.closed==0 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
}

#[derive(Accounts)]
#[instruction(sub_id:u16)]
pub struct CreateIsolated {
    #[account(mut)]
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.closed==0 && margin.mode==0 && margin.kind==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.domain==margin.domain @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=owner,space=8+Isolated::INIT_SPACE,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&sub_id.to_le_bytes()],bump)]
    pub position: BorshAccount<Isolated>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct OwnerIsolated {
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.closed==0 && margin.mode==0 && margin.kind==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&position.core.market.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,
        constraint=position.version==VERSION && position.closed==0 @ Fault::Inactive)]
    pub position: BorshAccount<Isolated>,
}

#[derive(Accounts)]
pub struct CrossMarket {
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,
        constraint=margin.version==VERSION && margin.closed==0 && margin.mode==1 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,constraint=market.version==VERSION && market.domain==margin.domain && market.cross_eligible==1 @ Fault::Mode)]
    pub market: BorshAccount<Market>,
}

#[derive(Accounts)]
pub struct Cash {
    pub owner: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,has_one=domain,
        constraint=margin.version==VERSION && margin.closed==0 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,
        constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: canonical vault signing authority; only clearing supplies its signer seeds.
    #[account(seeds=[b"vault_auth",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=domain.signer_bump)]
    pub vault_authority: UncheckedAccount,
    #[account(mut,seeds=[b"vault",&domain.id.to_le_bytes(),&0u16.to_le_bytes(),mint.address().as_ref()],bump=domain.vault_bump,
        address=domain.vault @ Fault::Mint,token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(mut,constraint=wallet.address()!=vault.address() @ Fault::Alias,token::mint=mint,token::authority=owner)]
    pub wallet: Box<Account<TokenAccount>>,
    pub token_program: Program<Token>,
}

#[derive(Accounts)]
pub struct InternalTransfer {
    pub owner: Signer,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&source.id.to_le_bytes()],bump=source.bump,has_one=owner,
        constraint=source.version==VERSION && source.closed==0 @ Fault::Inactive)]
    pub source: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&destination.id.to_le_bytes()],bump=destination.bump,has_one=owner,
        constraint=destination.version==VERSION && destination.closed==0 && destination.domain==source.domain && destination.address()!=source.address() @ Fault::Alias)]
    pub destination: Box<BorshAccount<Margin>>,
}

#[derive(Accounts)]
#[instruction(tag:u8,key:Address)]
pub struct GrantRole {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(init,payer=governance,space=8+Role::INIT_SPACE,seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[tag],key.as_ref()],bump)]
    pub role: BorshAccount<Role>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct UpdateRole {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"role",&domain.id.to_le_bytes(),&role.market.to_le_bytes(),&[role.tag],role.key.as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION @ Fault::Version)]
    pub role: BorshAccount<Role>,
}

#[derive(Accounts)]
pub struct ReleasePositionCash {
    pub owner: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"margin",owner.address().as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=owner,has_one=domain,
        constraint=margin.version==VERSION && margin.closed==0 && margin.mode==0 && margin.kind==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&position.core.market.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,
        constraint=position.version==VERSION && position.closed==0 @ Fault::Inactive)]
    pub position: BorshAccount<Isolated>,
    #[account(seeds=[b"risk_layout",&position.core.market.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==position.core.market @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct SettlementShard {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: u32,
    pub shard: u16,
    pub pool_subatoms: u128,
    pub dust_subatoms: u128,
    pub sequence: u64,
}
