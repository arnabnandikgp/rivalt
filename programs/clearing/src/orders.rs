use super::*;
use rivalt_v03_core::routing::{Candidate, Publication};

/// The serialized candidate order is ascending registration ID. Explicit quantity is zero in JIT.
#[derive(
    AnchorSerialize, AnchorDeserialize, IdlType, InitSpace, Clone, Copy, Default, PartialEq, Eq,
)]
pub struct SignedCandidate {
    pub id: u32,
    pub authority_epoch: u64,
    pub control_epoch: u64,
    pub shape_epoch: u64,
    pub depth_epoch: u64,
    pub exact_lots: u64,
}
impl SignedCandidate {
    pub(crate) fn epochs(self) -> Candidate {
        Candidate {
            id: self.id,
            authority_epoch: self.authority_epoch,
            control_epoch: self.control_epoch,
            shape_epoch: self.shape_epoch,
            depth_epoch: self.depth_epoch,
        }
    }
}
#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct RouteIntent {
    pub genesis: [u8; 32],
    pub schema: u8,
    pub signature_version: u16,
    pub market: u32,
    pub buy: bool,
    pub quantity: u64,
    pub all_in: u64,
    pub max_fee: u64,
    pub expected_margin_sequence: u64,
    pub expected_sequence: u64,
    pub expected_generation: u64,
    pub nonce: u64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
    pub candidates: Vec<SignedCandidate>,
}
/// The versioned instruction discriminator and wallet signature bind this finite search domain.
#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct AllocationMenu {
    pub gross_limit: u64,
    /// Zero selects canonical pricing. A positive generation binds the unique lane publication.
    pub generations: Vec<u64>,
    pub vectors: Vec<[u64; 3]>,
}
impl AllocationMenu {
    pub(crate) fn validate(&self, intent: &RouteIntent) -> Result<()> {
        let n = intent.candidates.len();
        require!(
            (1..=3).contains(&n)
                && n == self.generations.len()
                && intent.quantity > 0
                && (1..=16).contains(&self.vectors.len()),
            Fault::SignedOrder
        );
        for (i, v) in self.vectors.iter().enumerate() {
            require!(
                v[n..].iter().all(|q| *q == 0)
                    && v.iter().filter(|q| **q > 0).count() <= 2
                    && v.iter().try_fold(0u64, |t, q| t.checked_add(*q)) == Some(intent.quantity)
                    && !self.vectors[..i].contains(v),
                Fault::SignedOrder
            );
        }
        Ok(())
    }
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct ExecutionSource {
    pub maker: u32,
    pub lane: Address,
    pub publication: Address,
    pub family: u8,
    pub generation: u64,
    pub sequence: u64,
}
#[event]
pub struct ExecutionAuthorization {
    pub schema: u8,
    pub trader: Address,
    pub nonce: u64,
    pub policy: u8,
    pub fee_counter: Address,
    pub sources: Vec<ExecutionSource>,
}

#[derive(Accounts)]
pub struct ActivateMarket {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.market_id==market.id @ Fault::Market)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"ins",&market.id.to_le_bytes()],bump=insurance.bump,has_one=market,constraint=insurance.version==VERSION && insurance.funded>0 @ Fault::Backing)]
    pub insurance: BorshAccount<MarketInsurance>,
    #[account(seeds=[b"fee",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=fees.bump,has_one=market,constraint=fees.version==VERSION && fees.shard==0 @ Fault::Version)]
    pub fees: BorshAccount<FeeLane>,
    #[account(seeds=[b"exposure_cap",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,has_one=market,constraint=budget.version==VERSION && budget.assigned>0 && budget.assigned<=budget.maximum @ Fault::Capacity)]
    pub budget: BorshAccount<ExposureBudget>,
    #[account(seeds=[b"risk_layout",&market.id.to_le_bytes()],bump=layout.bump,has_one=domain,constraint=layout.version==VERSION && layout.market==market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
}
pub(crate) fn now() -> Result<Publication> {
    let c = Clock::get()?;
    Ok(Publication {
        slot: c.slot,
        time: c.unix_timestamp,
    })
}
pub(super) fn activate(ctx: &mut Context<ActivateMarket>, revision: u64) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        matches!(a.market_state.status, 0 | 3) && a.market_state.revision == revision,
        Fault::Market
    );
    a.risk.ordinary_snapshot(now()?, revision)?;
    advance(&mut a.market_state.revision)?;
    a.market_state.status = 2;
    a.risk.config_revision = a.market_state.revision;
    advance(&mut a.risk.sequence)?;
    Ok(())
}
// All policies share the same financial accounts within a schema. Older binaries retain
// their published fixed account order; schema 7 replaces the two global writers.
macro_rules! market_accounts {
    ($market:ident, $domain:ident; $($accounting:tt)*) => {
#[derive(Accounts)]
pub struct ExecuteMarket {
    pub signer: Signer,
    #[account(seeds=[b"domain",&$domain.id.to_le_bytes()],bump=$domain.bump,constraint=$domain.version==VERSION @ Fault::Version)]
    pub $domain: BorshAccount<Domain>,
    #[account(seeds=[b"sign",$domain.address().as_ref()],bump=signing.bump,has_one=$domain,constraint=signing.version==VERSION && signing.signature_version==rivalt_v03_core::routing::SIGNATURE_VERSION @ Fault::Domain)]
    pub signing: BorshAccount<OrderSigningDomain>,
    #[account(seeds=[b"market",&$market.id.to_le_bytes()],bump=$market.bump,has_one=$domain,constraint=$market.version==VERSION @ Fault::Version)]
    pub $market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&$market.id.to_le_bytes()],bump=market_state.bump,has_one=$market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"risk_snap",&$domain.id.to_le_bytes(),&$market.id.to_le_bytes()],bump=risk.bump,has_one=$market,has_one=$domain,constraint=risk.market_id==$market.id @ Fault::Market)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"risk_layout",&$market.id.to_le_bytes()],bump=layout.bump,has_one=$domain,constraint=layout.version==VERSION && layout.$market==$market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"exposure_cap",&$market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=budget.bump,has_one=$market,constraint=budget.version==VERSION @ Fault::Version)]
    pub budget: BorshAccount<ExposureBudget>,
    $($accounting)*
    #[account(mut,seeds=[b"margin",margin.owner.as_ref(),&margin.id.to_le_bytes()],bump=margin.bump,has_one=$domain,constraint=margin.version==VERSION && (margin.kind==0 || (cfg!(feature="research-owner-unwind") && margin.kind==1)) && margin.closed==0 && margin.home_shard==0 && margin.mode<=1 @ Fault::Inactive)]
    pub margin: Box<BorshAccount<Margin>>,
    #[account(mut,seeds=[b"exec",record.financial.as_ref()],bump=record.bump,has_one=$domain,constraint=record.version==VERSION && record.cross==margin.mode @ Fault::StaleMembership)]
    pub record: BorshAccount<ExecutionRecord>,
}
    };
}
#[cfg(not(feature = "local-unified"))]
market_accounts! {market, domain;
    #[account(mut,seeds=[b"fee",&market.id.to_le_bytes(),&0u16.to_le_bytes()],bump=fees.bump,has_one=market,constraint=fees.version==VERSION && fees.shard==0 @ Fault::Version)]
    pub fees: BorshAccount<FeeLane>,
    #[account(mut,seeds=[b"cash",&domain.id.to_le_bytes(),&0u16.to_le_bytes()],bump=ledger.bump,has_one=domain,constraint=ledger.version==CASH_VERSION && ledger.shard==0 @ Fault::Version)]
    pub ledger: BorshAccount<CashLedger>,
}
#[cfg(feature = "local-unified")]
market_accounts! {market, domain;
    #[account(mut,seeds=[b"fee_counter",market.address().as_ref(),&[fee_counter.shard]],bump=fee_counter.bump,has_one=market,constraint=fee_counter.version==VERSION && fee_counter.shard<FEE_COUNTER_COUNT @ Fault::Version)]
    pub fee_counter: BorshAccount<FeeCounter>,
}
