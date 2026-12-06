use super::*;
use anchor_spl::{
    mint::Mint,
    token::{Token, TokenAccount},
};

#[account(borsh)]
#[derive(InitSpace)]
pub struct MarketInsurance {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub vault: Address,
    pub vault_bump: u8,
    pub signer_bump: u8,
    pub funded: u64,
    pub sequence: u64,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct FeeLane {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub shard: u16,
    pub protocol_atoms: u64,
    pub insurance_atoms: u64,
    pub insurance_carry: u8,
    pub sequence: u64,
}
impl FeeLane {
    #[cfg(any(test, not(feature = "local-unified")))]
    pub(crate) fn accrue(&mut self, ledger: &mut CashLedger, amount: u64) -> Result<()> {
        let fee_sequence = self.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        let ledger_sequence = ledger.sequence.checked_add(1).ok_or(Fault::Arithmetic)?;
        self.post_components(ledger, amount)?;
        self.sequence = fee_sequence;
        ledger.sequence = ledger_sequence;
        Ok(())
    }

    pub(crate) fn post_components(&mut self, ledger: &mut CashLedger, amount: u64) -> Result<()> {
        let (insurance, protocol, carry) =
            rivalt_v03_core::settlement::classify_fee(amount.into(), self.insurance_carry)
                .map_err(|_| Fault::Arithmetic)?;
        let next_ins = self
            .insurance_atoms
            .checked_add(u64::try_from(insurance).map_err(|_| Fault::Arithmetic)?)
            .ok_or(Fault::Arithmetic)?;
        let next_protocol = self
            .protocol_atoms
            .checked_add(u64::try_from(protocol).map_err(|_| Fault::Arithmetic)?)
            .ok_or(Fault::Arithmetic)?;
        let total = ledger.allocated()?;
        let active = ledger
            .active_atoms
            .checked_sub(amount)
            .ok_or(Fault::Backing)?;
        let fees = ledger
            .fee_atoms
            .checked_add(amount)
            .ok_or(Fault::Arithmetic)?;
        require!(
            amount > 0
                && active
                    .checked_add(fees)
                    .and_then(|n| n.checked_add(ledger.settlement_atoms))
                    == Some(total),
            Fault::Backing
        );
        self.insurance_atoms = next_ins;
        self.protocol_atoms = next_protocol;
        self.insurance_carry = carry;
        ledger.active_atoms = active;
        ledger.fee_atoms = fees;
        Ok(())
    }
}

#[derive(Accounts)]
pub struct InitializeMarketReserves {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: Canonical signer for this market's physically separate insurance.
    #[account(seeds=[b"ins_auth",&market.id.to_le_bytes()],bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(init,payer=governance,seeds=[b"ins_vault",&market.id.to_le_bytes(),mint.address().as_ref()],bump,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(init,payer=governance,space=8+MarketInsurance::INIT_SPACE,seeds=[b"ins",&market.id.to_le_bytes()],bump)]
    pub insurance: BorshAccount<MarketInsurance>,
    #[account(init,payer=governance,space=8+FeeLane::INIT_SPACE,seeds=[b"fee",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub fees: BorshAccount<FeeLane>,
    #[account(init,payer=governance,space=8+SettlementShard::INIT_SPACE,seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump)]
    pub settlement: BorshAccount<SettlementShard>,
    pub token_program: Program<Token>,
    pub system_program: Program<System>,
}
pub(super) fn init(ctx: &mut Context<InitializeMarketReserves>) -> Result<()> {
    let a = &mut ctx.accounts;
    let i = &mut a.insurance;
    i.version = VERSION;
    i.bump = ctx.bumps.insurance;
    i.market = *a.market.address();
    i.vault = *a.insurance_vault.address();
    i.vault_bump = ctx.bumps.insurance_vault;
    i.signer_bump = ctx.bumps.insurance_authority;
    i.sequence = 1;
    a.settlement.version = VERSION;
    a.settlement.bump = ctx.bumps.settlement;
    a.settlement.domain = *a.domain.address();
    a.settlement.market = a.market.id;
    a.fees.version = VERSION;
    a.fees.market = *a.market.address();
    a.fees.bump = ctx.bumps.fees;
    a.fees.sequence = 1;
    Ok(())
}

#[derive(Accounts)]
pub struct TopUpInsurance {
    pub funder: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: BorshAccount<MarketInsurance>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: Canonical insurance authority of this market.
    #[account(seeds=[b"ins_auth",&market.id.to_le_bytes()],bump=insurance.signer_bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(mut,seeds=[b"ins_vault",&market.id.to_le_bytes(),mint.address().as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(mut,constraint=source.address()!=insurance_vault.address() @ Fault::Alias,token::mint=mint,token::authority=funder)]
    pub source: Box<Account<TokenAccount>>,
    pub token_program: Program<Token>,
}
pub(super) fn top_up(ctx: &mut Context<TopUpInsurance>, amount: u64) -> Result<()> {
    let a = &mut ctx.accounts;
    let before = a.insurance_vault.amount();
    let source = a.source.amount();
    require!(amount > 0 && before >= a.insurance.funded, Fault::Backing);
    let funded = a
        .insurance
        .funded
        .checked_add(amount)
        .filter(|x| *x <= MAX_ATOMS)
        .ok_or(Fault::Amount)?;
    let expected = before.checked_add(amount).ok_or(Fault::Arithmetic)?;
    token::transfer_checked(
        CpiContext::new(
            a.token_program.address(),
            TransferChecked {
                from: a.source.try_to_cpi_handle_mut()?,
                to: a.insurance_vault.try_to_cpi_handle_mut()?,
                mint: a.mint.to_cpi_handle(),
                authority: a.funder.to_cpi_handle(),
            },
        ),
        amount,
        6,
    )?;
    a.insurance_vault.revalidate_after_cpi()?;
    a.source.revalidate_after_cpi()?;
    require!(
        a.insurance_vault.amount() == expected
            && source.checked_sub(amount) == Some(a.source.amount()),
        Fault::Backing
    );
    a.insurance.funded = funded;
    advance(&mut a.insurance.sequence)?;
    emit!(InsuranceFunded {
        schema: VERSION,
        slot: Clock::get()?.slot,
        market: a.market.id,
        funder: *a.funder.address(),
        vault: a.insurance.vault,
        amount,
        funded,
        sequence: a.insurance.sequence
    });
    Ok(())
}

#[event]
pub struct InsuranceFunded {
    pub schema: u8,
    pub slot: u64,
    pub market: u32,
    pub funder: Address,
    pub vault: Address,
    pub amount: u64,
    pub funded: u64,
    pub sequence: u64,
}

#[derive(Accounts)]
pub struct SweepFees {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: BorshAccount<MarketInsurance>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: Canonical insurance authority of this market.
    #[account(seeds=[b"ins_auth",&market.id.to_le_bytes()],bump=insurance.signer_bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(mut,seeds=[b"ins_vault",&market.id.to_le_bytes(),mint.address().as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,
        constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
    /// CHECK: canonical vault signing authority; only clearing supplies its signer seeds.
    #[account(seeds=[b"vault_auth",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=domain.signer_bump)]
    pub vault_authority: UncheckedAccount,
    #[account(mut,seeds=[b"vault",&domain.id.to_le_bytes(),&0u16.to_le_bytes(),mint.address().as_ref()],bump=domain.vault_bump,
        address=domain.vault @ Fault::Mint,token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"fee",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=fees.bump,has_one=market,constraint=fees.version==VERSION && fees.shard==0 @ Fault::Version)]
    pub fees: BorshAccount<FeeLane>,
    pub token_program: Program<Token>,
}

pub(super) fn sweep(ctx: &mut Context<SweepFees>) -> Result<()> {
    let a = &mut ctx.accounts;
    let amount = a.fees.insurance_atoms;
    require!(amount > 0, Fault::Amount);
    let allocated = a.ledger.allocated()?;
    let source = a.vault.amount();
    let destination = a.insurance_vault.amount();
    require!(
        source >= allocated && destination >= a.insurance.funded && a.fees.insurance_carry < 4,
        Fault::Backing
    );
    let (remaining, funded) =
        rivalt_v03_core::settlement::move_funded(a.ledger.fee_atoms, a.insurance.funded, amount)
            .map_err(|_| Fault::Backing)?;
    let id = a.domain.id.to_le_bytes();
    let bump = [a.domain.signer_bump];
    let seeds: &[&[u8]] = &[b"vault_auth", &id, &[0, 0], &bump];
    token::transfer_checked(
        CpiContext::new_with_signer(
            a.token_program.address(),
            TransferChecked {
                from: a.vault.try_to_cpi_handle_mut()?,
                to: a.insurance_vault.try_to_cpi_handle_mut()?,
                mint: a.mint.to_cpi_handle(),
                authority: a.vault_authority.to_cpi_handle(),
            },
            &[seeds],
        ),
        amount,
        6,
    )?;
    a.vault.revalidate_after_cpi()?;
    a.insurance_vault.revalidate_after_cpi()?;
    require!(
        source.checked_sub(amount) == Some(a.vault.amount())
            && destination.checked_add(amount) == Some(a.insurance_vault.amount()),
        Fault::Backing
    );
    a.ledger.fee_atoms = remaining;
    a.insurance.funded = funded;
    a.fees.insurance_atoms = 0;
    advance(&mut a.ledger.sequence)?;
    advance(&mut a.insurance.sequence)?;
    advance(&mut a.fees.sequence)?;
    require!(
        allocated.checked_sub(amount) == Some(a.ledger.allocated()?),
        Fault::Backing
    );
    emit!(FeesSwept {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        shard: a.fees.shard,
        amount,
        source: *a.vault.address(),
        insurance_vault: *a.insurance_vault.address(),
        funded,
        protocol_atoms: a.fees.protocol_atoms,
        carry: a.fees.insurance_carry,
        source_balance: a.vault.amount(),
        destination_balance: a.insurance_vault.amount(),
        fee_sequence: a.fees.sequence,
        insurance_sequence: a.insurance.sequence
    });
    Ok(())
}

#[event]
pub struct FeesSwept {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub shard: u16,
    pub amount: u64,
    pub source: Address,
    pub insurance_vault: Address,
    pub funded: u64,
    pub protocol_atoms: u64,
    pub carry: u8,
    pub source_balance: u64,
    pub destination_balance: u64,
    pub fee_sequence: u64,
    pub insurance_sequence: u64,
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn original_cash_layout_is_not_a_successor_allocation_ledger() {
        use anchor_lang::AccountDeserialize;
        // Independently encoded, discriminated v1 with seven active atoms and sequence one.
        let mut old = CashLedger::DISCRIMINATOR.to_vec();
        old.extend_from_slice(&[1, 210]);
        old.extend_from_slice(&[5; 32]);
        old.extend_from_slice(&0u16.to_le_bytes());
        old.extend_from_slice(&7u64.to_le_bytes());
        old.extend_from_slice(&1u64.to_le_bytes());
        assert_eq!(old.len(), 60);
        assert!(CashLedger::try_deserialize(&mut &old[..]).is_err());
        old[8] = 2;
        old.extend_from_slice(&0u64.to_le_bytes());
        assert_eq!(old.len(), 68);
        assert!(CashLedger::try_deserialize(&mut &old[..]).is_err());
    }
    #[test]
    fn funded_fees_reclassify_cash_and_keep_micro_fee_carry() {
        let mut cl = CashLedger {
            version: CASH_VERSION,
            bump: 1,
            domain: ID,
            shard: 0,
            active_atoms: 5,
            fee_atoms: 0,
            settlement_atoms: 0,
            sequence: 1,
        };
        let mut fs = FeeLane {
            version: VERSION,
            bump: 0,
            market: ID,
            shard: 0,
            protocol_atoms: 0,
            insurance_atoms: 0,
            insurance_carry: 0,
            sequence: 1,
        };
        for (n, expected) in [(1, (1, 0, 1)), (2, (3, 0, 3)), (1, (3, 1, 0))] {
            fs.accrue(&mut cl, n).unwrap();
            assert_eq!(
                (fs.protocol_atoms, fs.insurance_atoms, fs.insurance_carry),
                expected
            );
            assert_eq!(cl.allocated().unwrap(), 5);
            assert_eq!(cl.fee_atoms, fs.protocol_atoms + fs.insurance_atoms);
        }
        assert!(fs.accrue(&mut cl, 2).is_err());
        assert_eq!(
            (cl.active_atoms, cl.fee_atoms, cl.sequence, fs.sequence),
            (1, 4, 4, 4)
        );
    }
}
