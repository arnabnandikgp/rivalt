//! A funded backstop acquires an entire authenticated generation at the frozen mark.
use super::insurance::InsuranceAccounts;
use super::*;
use anchor_spl::{
    mint::Mint,
    token::{Token, TokenAccount},
};
use rivalt_v03_core::{
    cohort::FundedCohort,
    default::{MarketPolicy, SettlementStatus},
    receipt::{Closure, FrozenMember, Generation, Progress, Receipt},
    takeover::{credit_residual, Receiver},
    SCALE,
};
#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, IdlType, Clone, Copy)]
pub struct ReceiptKey {
    pub source_page: Address,
    pub risk_shard: u16,
    pub side: u8,
    pub page_id: i64,
    pub offset: u8,
    pub incarnation: u64,
    pub generation: u64,
}
impl ReceiptKey {
    fn location(&self) -> Location {
        Location {
            side: self.side,
            page: self.page_id,
            offset: self.offset,
        }
    }

    fn origin(&self, market: u32) -> Generation {
        Generation {
            market,
            custody_shard: 0,
            risk_shard: self.risk_shard,
            short: self.side == 1,
            page: self.page_id,
            offset: self.offset,
            incarnation: self.incarnation,
            generation: self.generation,
        }
    }

    fn width_bounds(&self, width: i128) -> Result<(i128, i128)> {
        let tick = i128::from(self.page_id) * 64 + i128::from(self.offset);
        let lower = tick.checked_mul(width).ok_or(Fault::Arithmetic)?;
        Ok((lower, lower.checked_add(width).ok_or(Fault::Arithmetic)?))
    }
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct LiquidationReceipt {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub market: u32,
    pub origin: ReceiptKey,
    pub receiver: Address,
    pub width: i128,
    pub price: i128,
    pub funding_index: i128,
    pub initial_bps: u16,
    pub maintenance_bps: u16,
    pub funding_epoch: u64,
    pub policy_revision: u64,
    pub slot: u64,
    pub cell: Cohort,
    pub active_atoms: u64,
    pub pool_before: i128,
    pub draw_atoms: u64,
    pub claim_bound: i128,
    pub refund_bound: i128,
    pub equity: i128,
    pub deficit_bound: i128,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct LiquidationSettlement {
    pub version: u8,
    pub bump: u8,
    pub receipt: Address,
    pub remaining: u32,
    pub signed_remaining: i128,
    pub paid_units: i128,
    pub written_off_units: i128,
    pub finalized: bool,
    pub sequence: u64,
}
impl LiquidationReceipt {
    fn snapshot(&self) -> Snapshot {
        Snapshot {
            price: self.price,
            index: self.funding_index,
            initial_bps: self.initial_bps.into(),
            maintenance_bps: self.maintenance_bps.into(),
        }
    }
    fn active(&self, settlement: &LiquidationSettlement) -> Result<Receipt> {
        require!(!settlement.finalized, Fault::StaleMembership);
        let (lower, upper) = self.origin.width_bounds(self.width)?;
        let (receipt, _) = Receipt::commit(
            funded_cell(self.cell),
            lower,
            upper,
            self.snapshot(),
            self.pool_before,
            self.draw_atoms.into(),
        )
        .map_err(|_| Fault::Backing)?;
        require!(
            receipt.bounds().equity == self.equity
                && receipt.bounds().deficit == self.deficit_bound
                && receipt.reserves().claim_units == self.claim_bound
                && receipt.reserves().refund_units == self.refund_bound
                && receipt.reserves().draw_atoms == i128::from(self.draw_atoms),
            Fault::Backing
        );
        receipt
            .resume(Progress {
                members_left: settlement.remaining,
                signed_remaining: settlement.signed_remaining,
                paid_units: settlement.paid_units,
                written_off_units: settlement.written_off_units,
            })
            .map_err(|_| Fault::Backing.into())
    }
}
impl LiquidationSettlement {
    fn post(&mut self, receipt: Receipt) -> Result<()> {
        let p = receipt.progress();
        self.remaining = p.members_left;
        self.signed_remaining = p.signed_remaining;
        self.paid_units = p.paid_units;
        self.written_off_units = p.written_off_units;
        advance(&mut self.sequence)
    }
}
fn funded_cell(c: Cohort) -> FundedCohort {
    FundedCohort {
        members: c.members,
        generation: c.generation,
        q: c.q,
        w: c.w,
        cash: c.cash,
    }
}

#[derive(Accounts)]
pub struct ReceiptResources {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: Box<BorshAccount<Domain>>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION @ Fault::Version)]
    pub insurance: Box<BorshAccount<MarketInsurance>>,
    #[account(address=domain.mint @ Fault::Mint)]
    pub mint: Box<Account<Mint>>,
    #[account(seeds=[b"ins_auth",&market.id.to_le_bytes()],bump=insurance.signer_bump)]
    pub insurance_authority: UncheckedAccount,
    #[account(mut,seeds=[b"ins_vault",&market.id.to_le_bytes(),mint.address().as_ref()],bump=insurance.vault_bump,address=insurance.vault @ Fault::Backing,token::mint=mint,token::authority=insurance_authority)]
    pub insurance_vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,
        constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    #[account(seeds=[b"vault_auth",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=domain.signer_bump)]
    pub vault_authority: UncheckedAccount,
    #[account(mut,seeds=[b"vault",&domain.id.to_le_bytes(),&0u16.to_le_bytes(),mint.address().as_ref()],bump=domain.vault_bump,
        address=domain.vault @ Fault::Mint,token::mint=mint,token::authority=vault_authority)]
    pub vault: Box<Account<TokenAccount>>,
    #[account(mut,seeds=[b"settle",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=settlement.bump,has_one=domain,constraint=settlement.version==VERSION && settlement.market==market.id && settlement.shard==0 @ Fault::Version)]
    pub settlement: Box<BorshAccount<SettlementShard>>,
    #[account(mut,seeds=[b"ins_journal",domain.address().as_ref(),&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=journal.bump,has_one=insurance,has_one=market,has_one=domain,constraint=journal.version==VERSION && journal.shard==0 @ Fault::Version)]
    pub journal: Box<BorshAccount<InsuranceJournal>>,
    pub token_program: Program<Token>,
}
#[derive(Accounts)]
#[instruction(origin:ReceiptKey)]
pub struct CloseCohort {
    #[account(mut)]
    pub payer: Signer,
    pub funds: Nested<ReceiptResources>,
    #[account(seeds=[b"mstate",&funds.market.id.to_le_bytes()],bump=market_state.bump,constraint=market_state.market==*funds.market.address(),constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&funds.domain.id.to_le_bytes(),&funds.market.id.to_le_bytes()],bump=risk.bump,constraint=risk.domain==*funds.domain.address(),constraint=risk.market==*funds.market.address(),constraint=risk.version==VERSION && risk.market_id==funds.market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"risk_layout",&funds.market.id.to_le_bytes()],bump=layout.bump,constraint=layout.domain==*funds.domain.address(),constraint=layout.version==VERSION && layout.market==funds.market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(mut,seeds=[b"margin",receiver.owner.as_ref(),&receiver.id.to_le_bytes()],bump=receiver.bump,constraint=receiver.domain==*funds.domain.address(),constraint=receiver.version==VERSION && receiver.kind==backstop::BACKSTOP && receiver.mode==0 && receiver.closed==0 && receiver.home_shard==0 @ Fault::Mode)]
    pub receiver: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",receiver.address().as_ref(),&funds.market.id.to_le_bytes(),&receiver_position.sub_id.to_le_bytes()],bump=receiver_position.bump,constraint=receiver_position.margin==*receiver.address(),constraint=receiver_position.version==VERSION && receiver_position.closed==0 && receiver_position.core.market==funds.market.id @ Fault::Inactive)]
    pub receiver_position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",receiver_position.address().as_ref()],bump=receiver_record.bump,constraint=receiver_record.domain==*funds.domain.address(),constraint=receiver_record.version==VERSION && receiver_record.financial==*receiver_position.address() @ Fault::StaleMembership)]
    pub receiver_record: Box<BorshAccount<ExecutionRecord>>,
    #[account(seeds=[b"backstop_cap",receiver.address().as_ref(),&funds.market.id.to_le_bytes()],bump=capacity.bump,
        constraint=capacity.version==VERSION && capacity.active==1 && capacity.market==funds.market.id && capacity.margin==*receiver.address() && capacity.position==*receiver_position.address() @ Fault::Inactive)]
    pub capacity: Box<BorshAccount<BackstopCapacity>>,
    #[account(init,payer=payer,space=8+LiquidationReceipt::INIT_SPACE,seeds=[b"receipt",funds.domain.address().as_ref(),origin.source_page.as_ref(),&[origin.offset],&origin.incarnation.to_le_bytes(),&origin.generation.to_le_bytes()],bump)]
    pub receipt: Box<BorshAccount<LiquidationReceipt>>,
    #[account(init,payer=payer,space=8+LiquidationSettlement::INIT_SPACE,seeds=[b"receipt_settle",receipt.address().as_ref()],bump)]
    pub progress: Box<BorshAccount<LiquidationSettlement>>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct MaterializeReceipt {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=domain,constraint=margin.version==VERSION && margin.mode==0 && margin.closed==0 && margin.home_shard==0 @ Fault::Mode)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"iso",margin.address().as_ref(),&market.id.to_le_bytes(),&position.sub_id.to_le_bytes()],bump=position.bump,has_one=margin,constraint=position.version==VERSION && position.closed==0 && position.core.market==market.id @ Fault::Inactive)]
    pub position: Box<BorshAccount<Isolated>>,
    #[account(mut,seeds=[b"exec",position.address().as_ref()],bump=record.bump,has_one=domain,constraint=record.version==VERSION && record.financial==*position.address() @ Fault::StaleMembership)]
    pub record: Box<BorshAccount<ExecutionRecord>>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,
        constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: Box<BorshAccount<CashLedger>>,
    #[account(seeds=[b"receipt",receipt.domain.as_ref(),receipt.origin.source_page.as_ref(),&[receipt.origin.offset],&receipt.origin.incarnation.to_le_bytes(),&receipt.origin.generation.to_le_bytes()],bump=receipt.bump,constraint=receipt.version==VERSION @ Fault::Version)]
    pub receipt: Box<BorshAccount<LiquidationReceipt>>,
    #[account(mut,seeds=[b"receipt_settle",receipt.address().as_ref()],bump=progress.bump,has_one=receipt,constraint=progress.version==VERSION @ Fault::Version)]
    pub progress: Box<BorshAccount<LiquidationSettlement>>,
}
#[derive(Accounts)]
pub struct FinalizeReceipt {
    pub funds: Nested<ReceiptResources>,
    #[account(seeds=[b"receipt",receipt.domain.as_ref(),receipt.origin.source_page.as_ref(),&[receipt.origin.offset],&receipt.origin.incarnation.to_le_bytes(),&receipt.origin.generation.to_le_bytes()],bump=receipt.bump,constraint=receipt.version==VERSION @ Fault::Version)]
    pub receipt: Box<BorshAccount<LiquidationReceipt>>,
    #[account(mut,seeds=[b"receipt_settle",receipt.address().as_ref()],bump=progress.bump,has_one=receipt,constraint=progress.version==VERSION @ Fault::Version)]
    pub progress: Box<BorshAccount<LiquidationSettlement>>,
}

#[event]
pub struct CohortTakenOver {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub receipt: Address,
    pub origin: ReceiptKey,
    pub next_generation: u64,
    pub receiver_position: Address,
    pub quantity: i128,
    pub members: u32,
    pub cash_units: u128,
    pub active_atoms: u64,
    pub price: i128,
    pub funding_index: i128,
    pub equity: i128,
    pub claim_reserve: i128,
    pub refund_reserve: i128,
    pub insurance_draw: u64,
    pub available: i128,
    pub journal_t: i128,
    pub journal_s: i128,
    pub journal_x: i128,
}
#[event]
pub struct ReceiptMemberSettled {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub receipt: Address,
    pub position: Address,
    pub quantity: i64,
    pub funded: i128,
    pub debt_written_off: i128,
    pub signed_remaining: i128,
    pub remaining: u32,
    pub sequence: u64,
    pub journal_t: i128,
    pub journal_s: i128,
    pub journal_x: i128,
}
#[event]
pub struct ReceiptFinalized {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub receipt: Address,
    pub source: Address,
    pub paid: i128,
    pub written_off: i128,
    pub released: i128,
    pub refunded_atoms: u64,
    pub source_carry: u128,
    pub sequence: u64,
    pub journal_t: i128,
    pub journal_s: i128,
    pub journal_x: i128,
}
impl ReceiptResources {
    fn check_backing(&self) -> Result<u64> {
        let allocated = self.ledger.allocated()?;
        require!(self.vault.amount() >= allocated, Fault::Backing);
        Ok(allocated)
    }

    /// The one physical insurance source is bound to this market by the account context.
    fn post_insurance(
        &mut self,
        bound: i128,
        epoch: u64,
        refund: u64,
        carry: u128,
        face: i128,
    ) -> Result<u64> {
        let mut fund = InsuranceAccounts {
            insurance: &mut self.insurance,
            journal: &mut self.journal,
            mint: &self.mint,
            insurance_authority: &self.insurance_authority,
            insurance_vault: &mut self.insurance_vault,
            vault_authority: &self.vault_authority,
            token_program: &self.token_program,
        };
        let prior = fund.balances(
            self.market.id,
            0,
            &self.vault,
            self.settlement.pool_subatoms,
        )?;
        let drawn = if bound > 0 {
            prior
                .reserve(bound, epoch)
                .map_err(|_| Fault::InsuranceLimit)?
                .1
        } else {
            prior
        };
        let mut after = drawn;
        after.insurance_tokens = after
            .insurance_tokens
            .checked_add(i128::from(refund))
            .ok_or(Fault::Arithmetic)?;
        after.insurance_funded = after
            .insurance_funded
            .checked_add(i128::from(refund))
            .filter(|v| *v <= i128::from(MAX_ATOMS))
            .ok_or(Fault::Backing)?;
        after.custody_tokens = after
            .custody_tokens
            .checked_sub(i128::from(refund))
            .filter(|v| *v >= 0)
            .ok_or(Fault::Backing)?;
        after.refund_units = i128::try_from(carry).map_err(|_| Fault::Backing)?;
        require!((0..SCALE).contains(&after.refund_units), Fault::Backing);
        let moved = fund.transfer(&self.domain, &mut self.vault, prior, drawn, after, face)?;
        require!(moved.refund == refund, Fault::Backing);
        Ok(moved.draw)
    }
}

#[inline(never)]
pub(crate) fn close(
    ctx: &mut Context<CloseCohort>,
    origin: ReceiptKey,
    policy_revision: u64,
    receiver_sequence: u64,
) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let funds = &mut a.funds;
    require!(
        a.risk.settlement_status == 0 && a.risk.risk_policy_version == policy_revision,
        Fault::DefaultRestricted
    );
    require!(
        a.receiver_record.sequence == receiver_sequence,
        Fault::StaleMembership
    );
    require!(
        origin.incarnation == 1
            && origin.offset < 64
            && origin.side <= 1
            && origin.risk_shard < a.layout.shards,
        Fault::RiskLayout
    );
    let now = orders::now()?;
    require!(
        a.capacity.notice()?.accepts_new_takeover(now.time),
        Fault::BackstopNotice
    );
    let market = funds.market.id;
    let snapshot = a.risk.current_snapshot(now, a.market_state.revision)?;
    let location = origin.location();
    require!(
        origin.source_page == location.address(market, origin.risk_shard).0,
        Fault::RiskLayout
    );
    let idx = accounts.page(market, origin.risk_shard, location)?;
    let (cell, cash) = ticks::frozen_cell(
        &accounts.views[idx],
        &a.layout,
        origin.risk_shard,
        location,
        origin.generation,
    )?;
    // A receiver inside the retiring cell cannot serve simultaneously as a historical member.
    let rr = &a.receiver_record;
    require!(
        !(rr.indexed == 1
            && rr.shard == origin.risk_shard
            && rr.side == origin.side
            && rr.page_id == origin.page_id
            && rr.offset == origin.offset
            && rr.incarnation == origin.incarnation
            && rr.cohort_generation == origin.generation),
        Fault::Alias
    );
    let width = i128::from(a.layout.tick_width) * rivalt_v03_core::PRICE_QUANTUM;
    let pool_before = i128::try_from(funds.settlement.pool_subatoms).map_err(|_| Fault::Backing)?;
    let receiver = Receiver {
        position: a.receiver_position.core.financial()?,
        committed_cash: a.receiver_position.cash.into(),
        reserved_cash: a.receiver_position.core.reservations.into(),
        max_base: a.capacity.max_abs_base.into(),
        reserved_base: a.capacity.reserved_base.into(),
        stress_atoms: a.capacity.stress_atoms.into(),
    };
    let (plan, journal) = Closure::plan(
        origin.origin(market),
        width,
        funded_cell(cell),
        snapshot,
        MarketPolicy {
            market,
            revision: policy_revision,
            status: SettlementStatus::Normal,
            epoch: a.risk.default_epoch,
        },
        receiver,
        a.receiver_position.fraction().into(),
        pool_before,
        funds.insurance.funded.into(),
    )
    .map_err(|e| match e {
        rivalt_v03_core::Error::Restricted => Fault::NotLiquidatable,
        rivalt_v03_core::Error::Minimum => Fault::InsufficientFundedPool,
        rivalt_v03_core::Error::InsuranceCapacity => Fault::InsuranceLimit,
        rivalt_v03_core::Error::ReceiverCapacity => Fault::Capacity,
        rivalt_v03_core::Error::Bounds => Fault::Capacity,
        _ => Fault::Arithmetic,
    })?;
    let movement = Movement::plan(
        &mut accounts,
        &a.layout,
        &a.receiver_record,
        &a.receiver_position,
        plan.receiver_after,
        a.receiver_position.cash,
    )?;
    #[cfg(feature = "local-recovery-shadow")]
    let batch = {
        let mut batch = shadow::Batch::new(&a.layout);
        batch.capture_position(&mut accounts, &a.receiver_position)?;
        shadow::receipt(&mut accounts, &a.layout, *a.receipt.address(), &origin, true)?;
        batch
    };
    accounts.finish()?;
    let receipt = plan.receipt;
    let held = receipt.reserves();
    let bounds = receipt.bounds();
    let before = funds.check_backing()?;
    let draw = u64::try_from(held.draw_atoms).map_err(|_| Fault::Arithmetic)?;
    let (active, settled) = cash
        .reclassify(
            cell.members,
            funds.ledger.active_atoms,
            funds.ledger.settlement_atoms,
            draw,
        )
        .map_err(|_| Fault::Backing)?;
    if draw > 0 {
        let carry = funds.journal.refund_units;
        require!(
            funds.post_insurance(bounds.deficit, a.risk.funding_epoch, 0, carry, 0)? == draw,
            Fault::Backing
        );
    }
    let next = ticks::retire_cell(
        &mut accounts.views[idx],
        &a.layout,
        origin.risk_shard,
        location,
        cell,
    )?;
    funds.ledger.active_atoms = active;
    funds.ledger.settlement_atoms = settled;
    require!(
        Some(funds.check_backing()?) == before.checked_add(draw),
        Fault::Backing
    );
    advance(&mut funds.ledger.sequence)?;
    funds.settlement.pool_subatoms =
        u128::try_from(held.available_units).map_err(|_| Fault::Backing)?;
    advance(&mut funds.settlement.sequence)?;
    let r = &mut a.receipt;
    r.version = VERSION;
    r.bump = ctx.bumps.receipt;
    r.domain = *funds.domain.address();
    r.market = market;
    r.origin = origin;
    r.width = width;
    r.receiver = *a.receiver_position.address();
    r.price = snapshot.price;
    r.funding_index = snapshot.index;
    r.initial_bps = u16::try_from(snapshot.initial_bps).map_err(|_| Fault::Arithmetic)?;
    r.maintenance_bps = u16::try_from(snapshot.maintenance_bps).map_err(|_| Fault::Arithmetic)?;
    r.funding_epoch = a.risk.funding_epoch;
    r.policy_revision = policy_revision;
    r.slot = now.slot;
    r.cell = cell;
    r.active_atoms = cash.whole_atoms;
    r.pool_before = pool_before;
    r.draw_atoms = draw;
    r.equity = bounds.equity;
    r.deficit_bound = bounds.deficit;
    r.claim_bound = held.claim_units;
    r.refund_bound = held.refund_units;
    a.progress.version = VERSION;
    a.progress.bump = ctx.bumps.progress;
    a.progress.receipt = *r.address();
    a.progress.post(receipt)?;
    emit!(CohortTakenOver {
        schema: VERSION,
        domain: r.domain,
        market,
        receipt: *r.address(),
        origin,
        next_generation: next,
        receiver_position: r.receiver,
        quantity: cell.q,
        members: cell.members,
        cash_units: cell.cash,
        active_atoms: cash.whole_atoms,
        price: snapshot.price,
        funding_index: snapshot.index,
        equity: r.equity,
        claim_reserve: r.claim_bound,
        refund_reserve: r.refund_bound,
        insurance_draw: draw,
        available: held.available_units,
        journal_t: journal.claims,
        journal_s: journal.resources,
        journal_x: journal.adjustment
    });
    let positions = apply_movements(&mut accounts, &a.layout, &[(0, movement)])?;
    a.receiver_record.set_location(positions[0]);
    a.receiver_position.core.apply(plan.receiver_after)?;
    #[cfg(feature = "local-recovery-shadow")]
    batch.commit_position(&mut accounts, &a.receiver_position)?;
    advance(&mut a.receiver.sequence)?;
    advance(&mut a.receiver_record.sequence)?;
    advance(&mut a.receiver_record.order_nonce)?;
    Ok(())
}

#[inline(never)]
pub(crate) fn materialize(ctx: &mut Context<MaterializeReceipt>) -> Result<()> {
    let mut extras = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let r = &a.receipt;
    require!(
        r.domain == *a.domain.address()
            && r.market == a.market.id
            && a.margin.kind <= backstop::BACKSTOP,
        Fault::Domain
    );
    let rec = &a.record;
    require!(
        rec.cross == 0
            && rec.indexed == 1
            && rec.market == r.market
            && rec.shard == r.origin.risk_shard
            && rec.incarnation == r.origin.incarnation
            && rec.side == r.origin.side
            && rec.page_id == r.origin.page_id
            && rec.offset == r.origin.offset
            && rec.cohort_generation == r.origin.generation,
        Fault::StaleMembership
    );
    #[cfg(feature = "local-recovery-shadow")]
    let batch = {
        let layout = shadow::peer_layout(&mut extras, r.domain, r.market)?;
        let mut batch = shadow::Batch::new(&layout);
        batch.capture_position(&mut extras, &a.position)?;
        batch
    };
    let qty = a.position.core.q;
    let p = a.position.core.financial()?;
    let before = membership::TickMember::at(
        r.origin.location(),
        r.origin.generation,
        contribution(p, a.position.cash, a.position.fraction())?,
    )?;
    let mut marker = Some(FrozenMember {
        origin: r.origin.origin(r.market),
        position: p,
        funded_units: a.position.funded_units()?,
        reserved_atoms: a.position.core.reservations.into(),
    });
    let mut receipt = r.active(&a.progress)?;
    let (funded, delta) = receipt
        .materialize_member(
            r.origin.origin(r.market),
            r.width,
            r.snapshot(),
            &mut marker,
        )
        .map_err(|_| Fault::StaleMembership)?;
    let whole = if a.margin.kind == 0 {
        require!(a.position.fraction() == 0, Fault::Mode);
        let idx = extras.lookup(
            key(&[
                b"trader_residual",
                r.domain.as_ref(),
                a.margin.owner.as_ref(),
                &0u16.to_le_bytes(),
            ]),
            true,
            Fault::Domain,
        )?;
        let mut balance: TraderResidualBalance = extras.read(idx)?;
        require!(
            balance.version == VERSION
                && balance.owner == a.margin.owner
                && balance.domain == r.domain
                && balance.shard == 0,
            Fault::Domain
        );
        let credit = credit_residual(
            i128::try_from(balance.units).map_err(|_| Fault::Backing)?,
            funded,
        )
        .map_err(|_| Fault::Backing)?;
        let whole = u64::try_from(credit.credit_atoms).map_err(|_| Fault::Backing)?;
        a.margin.cash = a
            .margin
            .cash
            .checked_add(whole)
            .filter(|v| *v <= MAX_ATOMS)
            .ok_or(Fault::Arithmetic)?;
        balance.units = u128::try_from(credit.retained_units).map_err(|_| Fault::Backing)?;
        advance(&mut balance.sequence)?;
        extras.write(idx, &balance)?;
        a.position.cash = 0;
        whole
    } else {
        a.position.cash = u64::try_from(funded / SCALE).map_err(|_| Fault::Backing)?;
        a.position
            .set_fraction(u64::try_from(funded % SCALE).map_err(|_| Fault::Backing)?)?;
        a.position.cash
    };
    extras.finish()?;
    let allocated = a.ledger.allocated()?;
    a.ledger.settlement_atoms = a
        .ledger
        .settlement_atoms
        .checked_sub(whole)
        .ok_or(Fault::Backing)?;
    a.ledger.active_atoms = a
        .ledger
        .active_atoms
        .checked_add(whole)
        .ok_or(Fault::Backing)?;
    require!(a.ledger.allocated()? == allocated, Fault::Backing);
    advance(&mut a.ledger.sequence)?;
    a.position.core.apply(Position::default())?;
    #[cfg(feature = "local-recovery-shadow")]
    batch.commit_position(&mut extras, &a.position)?;
    a.record.set_location(None);
    advance(&mut a.record.sequence)?;
    advance(&mut a.record.order_nonce)?;
    advance(&mut a.margin.sequence)?;
    a.progress.post(receipt)?;
    emit!(membership::TickMembershipChanged {
        schema: VERSION,
        domain: r.domain,
        market: r.market,
        shard: r.origin.risk_shard,
        position: *a.position.address(),
        sequence: a.record.sequence,
        before: Some(before),
        after: None
    });
    emit!(ReceiptMemberSettled {
        schema: VERSION,
        domain: r.domain,
        market: r.market,
        receipt: *r.address(),
        position: *a.position.address(),
        quantity: qty,
        funded,
        debt_written_off: -delta.adjustment,
        remaining: a.progress.remaining,
        signed_remaining: a.progress.signed_remaining,
        sequence: a.progress.sequence,
        journal_t: delta.claims,
        journal_s: delta.resources,
        journal_x: delta.adjustment
    });
    Ok(())
}

#[inline(never)]
pub(crate) fn finalize(ctx: &mut Context<FinalizeReceipt>) -> Result<()> {
    #[cfg(not(feature = "local-recovery-shadow"))]
    require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
    #[cfg(feature = "local-recovery-shadow")]
    let mut extras = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let r = &a.receipt;
    let f = &mut a.funds;
    require!(
        r.domain == *f.domain.address() && r.market == f.market.id,
        Fault::Domain
    );
    let receipt = r.active(&a.progress)?;
    let end = receipt
        .finalize(i128::try_from(f.journal.refund_units).map_err(|_| Fault::Backing)?)
        .map_err(|_| Fault::Obligation)?;
    let refund = u64::try_from(end.refund_atoms).map_err(|_| Fault::Backing)?;
    let source = u128::try_from(end.source_units).map_err(|_| Fault::Backing)?;
    let before = f.check_backing()?;
    if r.draw_atoms > 0 {
        require!(
            f.post_insurance(
                0,
                r.funding_epoch,
                refund,
                source,
                a.progress.written_off_units
            )? == 0,
            Fault::Backing
        );
    } else {
        require!(
            refund == 0 && source == f.journal.refund_units && a.progress.written_off_units == 0,
            Fault::Backing
        );
    }
    f.ledger.settlement_atoms = f
        .ledger
        .settlement_atoms
        .checked_sub(refund)
        .ok_or(Fault::Backing)?;
    require!(
        Some(f.check_backing()?) == before.checked_sub(refund),
        Fault::Backing
    );
    advance(&mut f.ledger.sequence)?;
    f.settlement.pool_subatoms = f
        .settlement
        .pool_subatoms
        .checked_add(u128::try_from(end.release_units).map_err(|_| Fault::Backing)?)
        .filter(|v| *v <= u128::from(MAX_ATOMS) * SCALE as u128)
        .ok_or(Fault::Arithmetic)?;
    advance(&mut f.settlement.sequence)?;
    a.progress.finalized = true;
    #[cfg(feature = "local-recovery-shadow")]
    {
        let layout = shadow::peer_layout(&mut extras, r.domain, r.market)?;
        shadow::receipt(&mut extras, &layout, *r.address(), &r.origin, false)?;
        extras.finish()?;
    }
    advance(&mut a.progress.sequence)?;
    emit!(ReceiptFinalized {
        schema: VERSION,
        domain: r.domain,
        market: r.market,
        receipt: *r.address(),
        source: *f.insurance_vault.address(),
        paid: a.progress.paid_units,
        written_off: a.progress.written_off_units,
        released: end.release_units,
        refunded_atoms: refund,
        source_carry: source,
        sequence: a.progress.sequence,
        journal_t: end.journal.claims,
        journal_s: end.journal.resources,
        journal_x: end.journal.adjustment
    });
    Ok(())
}
