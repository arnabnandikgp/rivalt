//! Individual liquidation of an ordinary isolated trader into an exclusively funded backstop.
use super::insurance::InsuranceAccounts;
use super::*;
use anchor_spl::{
    mint::Mint,
    token::{Token, TokenAccount},
};
use rivalt_v03_core::{
    default::{MarketPolicy, SettlementStatus},
    takeover::{value, Receiver},
};

/// Funded subatom remainder across this owner's isolated takeovers in one custody shard.
#[account(borsh)]
#[derive(InitSpace)]
pub struct TraderResidualBalance {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub owner: Address,
    pub shard: u16,
    pub units: u128,
    pub sequence: u64,
}

#[derive(Accounts)]
pub struct PrepareTraderResidual {
    #[account(mut)]
    pub payer: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.kind==0 && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(init,payer=payer,space=8+TraderResidualBalance::INIT_SPACE,seeds=[b"trader_residual",domain.address().as_ref(),margin.owner.as_ref(),&0u16.to_le_bytes()],bump)]
    pub residual: Box<BorshAccount<TraderResidualBalance>>,
    pub system_program: Program<System>,
}

pub(crate) fn prepare(ctx: &mut Context<PrepareTraderResidual>) -> Result<()> {
    let a = &mut ctx.accounts;
    a.residual.version = VERSION;
    a.residual.bump = ctx.bumps.residual;
    a.residual.domain = *a.domain.address();
    a.residual.owner = a.margin.owner;
    Ok(())
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct TakeoverGuard {
    pub generation: u64,
    pub trader_sequence: u64,
    pub receiver_sequence: u64,
    pub policy_revision: u64,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct IndividualClosure {
    pub version: u8,
    pub bump: u8,
    pub position: Address,
    pub receiver_position: Address,
    pub market: u32,
    pub generation: u64,
    pub price: i128,
    pub funding_index: i128,
    pub funding_epoch: u64,
    pub slot: u64,
    pub quantity: i64,
    /// Historical attribution only. The flat position owns the actual claim.
    pub frozen_claim_epoch: Option<u64>,
    pub trading: i128,
    pub funding: i128,
}

#[derive(Accounts)]
pub struct TakePositions {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.kind==0 && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
    #[account(mut,seeds=[b"margin",receiver.owner.as_ref(),&receiver.id.to_le_bytes()],bump=receiver.bump,has_one=domain,constraint=receiver.version==VERSION && receiver.kind==backstop::BACKSTOP && receiver.mode==0 && receiver.closed==0 && receiver.home_shard==0 @ Fault::Mode)]
    pub receiver: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",receiver.address().as_ref(),&market.id.to_le_bytes(),&receiver_position.sub_id.to_le_bytes()],bump=receiver_position.bump,constraint=receiver_position.margin==*receiver.address(),constraint=receiver_position.version==VERSION && receiver_position.closed==0 && receiver_position.core.market==market.id @ Fault::Inactive)]
    pub receiver_position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",receiver_position.address().as_ref()],bump=receiver_record.bump,has_one=domain,constraint=receiver_record.version==VERSION && receiver_record.financial==*receiver_position.address() @ Fault::StaleMembership)]
    pub receiver_record: Box<BorshAccount<ExecutionRecord>>,
    #[account(seeds=[b"backstop_cap",receiver.address().as_ref(),&market.id.to_le_bytes()],bump=capacity.bump,
        constraint=capacity.version==VERSION && capacity.active==1 && capacity.market==market.id && capacity.margin==*receiver.address() && capacity.position==*receiver_position.address() @ Fault::Inactive)]
    pub capacity: Box<BorshAccount<BackstopCapacity>>,
    #[account(mut,seeds=[b"trader_residual",domain.address().as_ref(),margin.owner.as_ref(),&0u16.to_le_bytes()],bump=residual.bump,has_one=domain,
        constraint=residual.version==VERSION && residual.owner==margin.owner && residual.shard==0 @ Fault::Domain)]
    pub residual: Box<BorshAccount<TraderResidualBalance>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
}

#[derive(Accounts)]
#[instruction(guard:TakeoverGuard)]
pub struct TakeIsolated {
    #[account(mut)]
    pub payer: Signer,
    pub positions: Nested<TakePositions>,
    #[account(constraint=*vault.address()==positions.domain.vault @ Fault::Backing)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(init,payer=payer,space=8+IndividualClosure::INIT_SPACE,seeds=[b"individual_close",positions.position.address().as_ref(),&guard.generation.to_le_bytes()],bump)]
    pub closure: Box<BorshAccount<IndividualClosure>>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
#[instruction(guard:TakeoverGuard)]
pub struct InsuredTakeIsolated {
    #[account(mut)]
    pub payer: Signer,
    pub positions: Nested<TakePositions>,
    #[account(mut,constraint=*vault.address()==positions.domain.vault @ Fault::Backing,token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(init,payer=payer,space=8+IndividualClosure::INIT_SPACE,seeds=[b"individual_close",positions.position.address().as_ref(),&guard.generation.to_le_bytes()],bump)]
    pub closure: Box<BorshAccount<IndividualClosure>>,
    pub system_program: Program<System>,
    #[account(mut,seeds=[b"ins",&positions.market.id.to_le_bytes()],bump=insurance.bump,
        constraint=insurance.version==VERSION && insurance.market==*positions.market.address() @ Fault::Market)]
    pub insurance: Box<BorshAccount<MarketInsurance>>,
    #[account(mut,seeds=[b"ins_journal",positions.domain.address().as_ref(),&positions.market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=insurance,
        constraint=journal.version==VERSION && journal.shard==0 && journal.domain==*positions.domain.address() && journal.market==*positions.market.address() @ Fault::Version)]
    pub journal: Box<BorshAccount<InsuranceJournal>>,
    #[account(constraint=*mint.address()==positions.domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    /// CHECK: canonical authority of the originating market insurance.
    #[account(seeds=[b"ins_auth",&positions.market.id.to_le_bytes()],bump=insurance.signer_bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(mut,seeds=[b"ins_vault",&positions.market.id.to_le_bytes(),mint.address().as_ref()],bump=insurance.vault_bump,constraint=*insurance_vault.address()==insurance.vault @ Fault::Backing,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    /// CHECK: physical shard signer for refunds only.
    #[account(seeds=[b"vault_auth",&positions.domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=positions.domain.signer_bump)]
    pub vault_authority: UncheckedAccount,
    pub token_program: Program<Token>,
}

#[event]
pub struct IsolatedTakenOver {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub closure: Address,
    pub position: Address,
    pub receiver_position: Address,
    pub quantity: i64,
    pub price: i128,
    pub funding_index: i128,
    pub surplus_bps: i128,
    pub equity: i128,
    pub cash_before: u64,
    pub root_credit: u64,
    pub residual_before: u128,
    pub residual_after: u128,
    pub pool_before: u128,
    pub pool_after: u128,
    pub frozen_claim_epoch: Option<u64>,
    pub trading: i128,
    pub funding: i128,
}

#[inline(never)]
pub(crate) fn take(ctx: &mut Context<TakeIsolated>, guard: TakeoverGuard) -> Result<()> {
    let pages = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    transfer(
        &mut a.positions,
        &mut a.vault,
        &mut a.closure,
        ctx.bumps.closure,
        guard,
        pages,
        None,
    )
}

#[inline(never)]
pub(crate) fn take_insured(
    ctx: &mut Context<InsuredTakeIsolated>,
    guard: TakeoverGuard,
) -> Result<()> {
    let pages = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let fund = InsuranceAccounts {
        insurance: &mut a.insurance,
        journal: &mut a.journal,
        mint: &a.mint,
        insurance_authority: &a.insurance_authority,
        insurance_vault: &mut a.insurance_vault,
        vault_authority: &a.vault_authority,
        token_program: &a.token_program,
    };
    transfer(
        &mut a.positions,
        &mut a.vault,
        &mut a.closure,
        ctx.bumps.closure,
        guard,
        pages,
        Some(fund),
    )
}

#[event]
pub struct TakeoverInsured {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub closure: Address,
    pub source: Address,
    pub custody: Address,
    pub draw: u64,
    pub refund: u64,
    pub face_units: i128,
    pub source_refund_units: u128,
    pub gross_drawn: u64,
    pub funding_epoch: u64,
    pub journal_sequence: u64,
}

#[inline(never)]
fn transfer(
    a: &mut TakePositions,
    vault: &mut Account<TokenAccount>,
    case: &mut BorshAccount<IndividualClosure>,
    bump: u8,
    guard: TakeoverGuard,
    mut pages: Accounts,
    insurance: Option<InsuranceAccounts>,
) -> Result<()> {
    require!(
        a.position.address() != a.receiver_position.address(),
        Fault::Alias
    );
    require!(
        a.position.core.generation == guard.generation
            && a.record.sequence == guard.trader_sequence
            && a.receiver_record.sequence == guard.receiver_sequence,
        Fault::StaleMembership
    );
    require!(
        a.risk.risk_policy_version == guard.policy_revision,
        Fault::DefaultEpoch
    );
    require!(a.position.core.reservations == 0, Fault::Obligation);
    let now = orders::now()?;
    require!(
        a.capacity.notice()?.accepts_new_takeover(now.time),
        Fault::BackstopNotice
    );
    let snapshot = a.risk.current_snapshot(now, a.market_state.revision)?;
    let policy = MarketPolicy {
        market: a.market.id,
        revision: a.risk.risk_policy_version,
        status: if a.risk.settlement_status == 1 {
            SettlementStatus::Pending
        } else {
            SettlementStatus::Normal
        },
        epoch: a.risk.default_epoch,
    };
    let valuation = value(
        a.market.id,
        snapshot,
        a.position.core.financial()?,
        a.position.cash.into(),
        0,
        Receiver {
            position: a.receiver_position.core.financial()?,
            committed_cash: a.receiver_position.cash.into(),
            reserved_cash: a.receiver_position.core.reservations.into(),
            max_base: a.capacity.max_abs_base.into(),
            reserved_base: a.capacity.reserved_base.into(),
            stress_atoms: a.capacity.stress_atoms.into(),
        },
    )
    .map_err(|e| match e {
        rivalt_v03_core::Error::Restricted => Fault::NotLiquidatable,
        rivalt_v03_core::Error::Minimum | rivalt_v03_core::Error::Bounds => Fault::Capacity,
        _ => Fault::Arithmetic,
    })?;
    let (shard_idx, mut shard) =
        withdrawal::settlement_shard(&mut pages, *a.domain.address(), a.market.id)?;
    let pool_before = shard.pool_subatoms;
    let residual_before = a.residual.units;
    let pool = i128::try_from(pool_before).map_err(|_| Fault::Backing)?;
    let carry = i128::try_from(residual_before).map_err(|_| Fault::Backing)?;
    let total = a.ledger.allocated()?;
    require!(vault.amount() >= total, Fault::Backing);
    let (allocation, face, net_draw) = if let Some(mut fund) = insurance {
        require!(valuation.equity < 0, Fault::NoVerifiedDeficit);
        let prior = fund.balances(a.market.id, a.ledger.shard, vault, pool_before)?;
        let plan = valuation
            .insure(policy, prior, carry, a.risk.funding_epoch)
            .map_err(|_| Fault::InsuranceLimit)?;
        let face = plan.writeoff_journal.claims;
        let movement = fund.transfer(&a.domain, vault, prior, plan.drawn, plan.settled, face)?;
        let net = movement
            .draw
            .checked_sub(movement.refund)
            .ok_or(Fault::Backing)?;
        emit!(TakeoverInsured {
            schema: VERSION,
            domain: *a.domain.address(),
            market: a.market.id,
            closure: *case.address(),
            source: *fund.insurance_vault.address(),
            custody: *vault.address(),
            draw: movement.draw,
            refund: movement.refund,
            face_units: face,
            source_refund_units: fund.journal.refund_units,
            gross_drawn: fund.journal.gross_drawn,
            funding_epoch: a.risk.funding_epoch,
            journal_sequence: fund.journal.sequence
        });
        (plan.closure, face, net)
    } else {
        let plan = valuation.allocate(policy, pool, carry).map_err(|e| {
            if e == rivalt_v03_core::Error::Minimum {
                Fault::InsufficientFundedPool
            } else {
                Fault::Arithmetic
            }
        })?;
        require!(plan.required_insurance_units == 0, Fault::InsuranceLimit);
        (plan, 0, 0)
    };
    let credit =
        u64::try_from(allocation.trader_residual.credit_atoms).map_err(|_| Fault::Arithmetic)?;
    let cash = a.position.cash;
    let scale = rivalt_v03_core::SCALE;
    // Collections come from trader cash. Only the actual insurance loss belongs to the pool.
    require!(
        (i128::from(cash) - i128::from(credit)) * scale + face
            == allocation.pool_units - pool + allocation.trader_residual.retained_units - carry,
        Fault::Backing
    );
    let moves = [
        (
            0,
            Movement::plan(
                &mut pages,
                &a.layout,
                &a.record,
                &a.position,
                allocation.trader_flat,
                0,
            )?,
        ),
        (
            1,
            Movement::plan(
                &mut pages,
                &a.layout,
                &a.receiver_record,
                &a.receiver_position,
                valuation.receiver_after,
                a.receiver_position.cash,
            )?,
        ),
    ];
    pages.finish()?;
    let locations = apply_movements(&mut pages, &a.layout, &moves)?;
    a.record.set_location(locations[0]);
    a.receiver_record.set_location(locations[1]);
    let quantity = a.position.core.q;
    a.position.core.apply(allocation.trader_flat)?;
    a.receiver_position.core.apply(valuation.receiver_after)?;
    a.position.cash = 0;
    a.margin.cash = a
        .margin
        .cash
        .checked_add(credit)
        .filter(|v| *v <= MAX_ATOMS)
        .ok_or(Fault::Arithmetic)?;
    advance(&mut a.margin.sequence)?;
    advance(&mut a.receiver.sequence)?;
    advance(&mut a.record.sequence)?;
    advance(&mut a.receiver_record.sequence)?;
    advance(&mut a.record.order_nonce)?;
    advance(&mut a.receiver_record.order_nonce)?;
    let settled = i128::from(a.ledger.settlement_atoms) + i128::from(cash) - i128::from(credit)
        + i128::from(net_draw);
    a.ledger.settlement_atoms = u64::try_from(settled).map_err(|_| Fault::Backing)?;
    a.ledger.active_atoms = a
        .ledger
        .active_atoms
        .checked_sub(cash)
        .and_then(|v| v.checked_add(credit))
        .ok_or(Fault::Backing)?;
    require!(
        Some(a.ledger.allocated()?) == total.checked_add(net_draw)
            && vault.amount() >= a.ledger.allocated()?,
        Fault::Backing
    );
    advance(&mut a.ledger.sequence)?;
    a.residual.units =
        u128::try_from(allocation.trader_residual.retained_units).map_err(|_| Fault::Arithmetic)?;
    advance(&mut a.residual.sequence)?;
    shard.pool_subatoms = u128::try_from(allocation.pool_units).map_err(|_| Fault::Backing)?;
    advance(&mut shard.sequence)?;
    pages.write(shard_idx, &shard)?;
    case.version = VERSION;
    case.bump = bump;
    case.position = *a.position.address();
    case.receiver_position = *a.receiver_position.address();
    case.generation = guard.generation;
    case.market = a.market.id;
    case.price = snapshot.price;
    case.funding_index = snapshot.index;
    case.funding_epoch = a.risk.funding_epoch;
    case.slot = now.slot;
    case.quantity = quantity;
    case.frozen_claim_epoch = allocation.frozen_claim_epoch;
    case.trading = allocation.trader_flat.trading;
    case.funding = allocation.trader_flat.funding;
    emit!(IsolatedTakenOver {
        schema: VERSION,
        domain: *a.domain.address(),
        market: a.market.id,
        closure: *case.address(),
        position: case.position,
        receiver_position: case.receiver_position,
        quantity,
        price: snapshot.price,
        funding_index: snapshot.index,
        surplus_bps: valuation.maintenance_surplus_bps,
        equity: valuation.equity,
        cash_before: cash,
        root_credit: credit,
        residual_before,
        residual_after: a.residual.units,
        pool_before,
        pool_after: shard.pool_subatoms,
        frozen_claim_epoch: case.frozen_claim_epoch,
        trading: case.trading,
        funding: case.funding,
    });
    Ok(())
}
