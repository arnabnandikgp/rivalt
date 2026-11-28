//! Critical current event schemas; historical journal tags stay versioned.
use crate::state::*;
use anchor_lang::prelude::*;

#[event]
pub struct LiquidityRegistryChanged {
    pub venue: Address,
    pub slot: u64,
    pub registry: Address,
    pub state: crate::state::liquidity::LiquidityRegistryPayload,
}

#[event]
pub struct ListedFundingChanged {
    pub venue: Address,
    pub slot: u64,
    pub listing: Address,
    pub funding: Address,
    pub configuration: Address,
    pub values: crate::state::accounts::ListedFundingValues,
    pub publisher: crate::state::liquidity::FundingPublisherPayload,
    pub report: Option<crate::state::liquidity::FundingReport>,
}

#[event]
pub struct ListedLiquiditySealed {
    pub venue: Address,
    pub slot: u64,
    pub listing: Address,
    pub registry: Address,
    pub state: crate::state::liquidity::LiquidityRegistryPayload,
}

#[event]
pub struct ListedMakerAdmitted {
    pub venue: Address,
    pub slot: u64,
    pub registration: Address,
    pub capital_binding: Address,
    pub state: crate::state::liquidity::MakerRegistrationPayload,
}

#[event]
pub struct LiquidityMakerChanged {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub market_state: MarketSnapshot,
    pub registration: Address,
    pub state: crate::state::liquidity::MakerRegistrationPayload,
    pub operation: u8,
}

/// Version-3 custody payloads are scalar snapshots, never nested account types.
#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct AccountCashSnapshot {
    pub margin: Address,
    pub portfolio: Address,
    pub owner: Address,
    pub subaccount_index: u32,
    pub id: u64,
    pub mode: u8,
    pub isolated_market_index: u8,
    pub role: u8,
    pub cash: u64,
    pub state_version: u64,
    pub lifecycle: u8,
    pub activation_generation: u64,
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct MarketLedgerSnapshot {
    pub ledger: Address,
    pub market: Address,
    pub market_index: u8,
    pub settlement: u64,
    pub insurance: u64,
    pub fees: u64,
    pub insurance_fee_remainder: u8,
    pub version: u64,
    pub liability_version: u64,
    pub backing: crate::state::accounts::BackingState,
}

#[event]
pub struct AccountCustodyChanged {
    pub schema_version: u16,
    pub profile_version: u16,
    pub domain: [u8; 32],
    pub venue: Address,
    pub slot: u64,
    /// 0 venue, 1 market, 2 portfolio, 3 margin, 4 deposit, 5 withdrawal,
    /// 6 cash transfer, 7 pause, 8 surplus classification, 9 reserve seed, 10 registry.
    pub kind: u8,
    pub actor: Address,
    pub subject: Address,
    pub index: u32,
    pub amount: u64,
    pub members: Vec<AccountCashSnapshot>,
    pub ledgers: Vec<MarketLedgerSnapshot>,
    pub authority: Address,
    pub fee_authority: Address,
    pub reserve_authority: Address,
    pub reserve_destination_owner: Address,
    pub quote_mint: Address,
    pub vault: Address,
    pub markets: [Address; 2],
    pub market_count: u8,
    pub insurance_fee_share_bps: u16,
    pub mode: u8,
    pub paused: bool,
    pub safety_epoch: u64,
    pub terms_epoch: u64,
    pub config_epoch: u64,
    pub allocated_vault: Option<u64>,
    pub membership_version: Option<u64>,
    pub member_count: Option<u64>,
    pub registered_count: Option<u64>,
    pub next_member_id: Option<u64>,
    pub actual_vault: Option<u64>,
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct MarginAccountSnapshot {
    pub schema_version: u16,
    pub revision: u64,
    pub venue: Address,
    pub portfolio: Address,
    pub owner: Address,
    pub subaccount_index: u32,
    pub id: u64,
    pub mode: u8,
    pub isolated_market_index: u8,
    pub role: u8,
    pub cash: u64,
    pub positions: [crate::state::Position; 2],
    pub nonce: u64,
    pub state_version: u64,
    pub delegate: Address,
    pub delegate_expiry_slot: u64,
    pub delegate_epoch: u64,
    pub reserved: u64,
    pub book: crate::state::OrderBook,
    pub lifecycle: u8,
    pub activation_generation: u64,
    pub backing_epochs: [u64; 2],
    pub bump: u8,
}

impl From<&crate::state::accounts::MarginAccount> for MarginAccountSnapshot {
    fn from(state: &crate::state::accounts::MarginAccount) -> Self {
        Self {
            schema_version: state.schema_version,
            revision: state.revision,
            venue: state.venue,
            portfolio: state.portfolio,
            owner: state.owner,
            subaccount_index: state.subaccount_index,
            id: state.id,
            mode: state.mode,
            isolated_market_index: state.isolated_market_index,
            role: state.role,
            cash: state.cash,
            positions: state.positions,
            nonce: state.nonce,
            state_version: state.state_version,
            delegate: state.delegate,
            delegate_expiry_slot: state.delegate_expiry_slot,
            delegate_epoch: state.delegate_epoch,
            reserved: state.reserved,
            book: state.book,
            lifecycle: state.lifecycle,
            activation_generation: state.activation_generation,
            backing_epochs: state.backing_epochs,
            bump: state.bump,
        }
    }
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct MarketSnapshot {
    pub schema_version: u16,
    pub revision: u64,
    pub venue: Address,
    pub index: u8,
    pub symbol: [u8; 8],
    pub lots_per_unit: u64,
    pub cross_eligible: bool,
    pub terms_epoch: u64,
    pub config_epoch: u64,
    pub funding_index_scaled: i128,
    pub funding_time: i64,
    pub gross_lots: u64,
    pub observation_sequence: u64,
    pub reference_price: u64,
    pub lower: u64,
    pub upper: u64,
    pub valid_from: u64,
    pub valid_until: u64,
    pub oracle: crate::state::OracleState,
    pub bump: u8,
}

impl From<&crate::state::accounts::Market> for MarketSnapshot {
    fn from(state: &crate::state::accounts::Market) -> Self {
        Self {
            schema_version: state.schema_version,
            revision: state.revision,
            venue: state.venue,
            index: state.index,
            symbol: state.symbol,
            lots_per_unit: state.lots_per_unit,
            cross_eligible: state.cross_eligible,
            terms_epoch: state.terms_epoch,
            config_epoch: state.config_epoch,
            funding_index_scaled: state.funding_index_scaled,
            funding_time: state.funding_time,
            gross_lots: state.gross_lots,
            observation_sequence: state.observation_sequence,
            reference_price: state.reference_price,
            lower: state.lower,
            upper: state.upper,
            valid_from: state.valid_from,
            valid_until: state.valid_until,
            oracle: state.oracle,
            bump: state.bump,
        }
    }
}

#[event]
pub struct AccountOracleChanged {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub state: MarketSnapshot,
}

#[event]
pub struct AccountOrderChanged {
    pub venue: Address,
    pub slot: u64,
    pub margin: Address,
    pub state: MarginAccountSnapshot,
    pub markets: Vec<MarketSnapshot>,
}

#[event]
pub struct FundingPublisherChanged {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub configuration: Address,
    pub state: crate::state::liquidity::FundingPublisherPayload,
    pub market_state: MarketSnapshot,
}

#[event]
pub struct FundingReportAccepted {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub publisher: Address,
    pub report: crate::state::liquidity::FundingReport,
    pub state: MarketSnapshot,
}

#[event]
pub struct AccountAuthorityChanged {
    pub venue: Address,
    pub slot: u64,
    pub margin: Address,
    pub state: MarginAccountSnapshot,
}

#[event]
pub struct LiquidityRouteExecuted {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub market_state: MarketSnapshot,
    pub other_market_state: Option<MarketSnapshot>,
    pub nonce: u64,
    pub side: u8,
    pub lots: u64,
    pub gross_quote: u64,
    pub fee: u64,
    pub insurance_credit: u64,
    pub retained_fee: u64,
    pub carry_before: u8,
    pub carry_after: u8,
    pub ledger: MarketLedgerSnapshot,
    pub other_ledger: Option<MarketLedgerSnapshot>,
    pub order_id: u64,
    pub order_version: u64,
    pub root_states: Vec<MarginAccountSnapshot>,
    pub maker_states: Vec<crate::state::liquidity::MakerRegistrationPayload>,
    pub legs: Vec<crate::state::liquidity::ExecutedLeg>,
}

// The two route events share the financial payload. The lane event carries
// the earned funding so consumers can combine the fill with its physical checkpoint.
macro_rules! fee_route_event {
    ($name:ident, $pending:ident $(, $field:ident: $ty:ty)*) => {
#[event]
pub struct $name {
    pub venue: Address,
    pub slot: u64,
    pub market: Address,
    pub market_state: MarketSnapshot,
    pub other_market_state: Option<MarketSnapshot>,
    pub nonce: u64,
    pub side: u8,
    pub lots: u64,
    pub gross_quote: u64,
    pub fee: u64,
    pub lane_collected: u128,
    pub $pending: u64,
    pub ledger: MarketLedgerSnapshot,
    pub other_ledger: Option<MarketLedgerSnapshot>,
    pub order_id: u64,
    pub order_version: u64,
    pub root_states: Vec<MarginAccountSnapshot>,
    pub maker_states: Vec<crate::state::liquidity::MakerRegistrationPayload>,
    pub legs: Vec<crate::state::liquidity::ExecutedLeg>,
        $(pub $field: $ty,)*
        }
    };
}
fee_route_event!(LiquidityRouteFeeRecorded, market_pending);

/// Additional full maker snapshots from the same atomic route and trader nonce.
/// The first receipt includes the aggregate FILLED lots, gross and fee and its
/// first two maker entries. Each continuation repeats its zero-based offset.
#[event]
pub struct MakerFillContinuation {
    pub venue: Address,
    pub market: Address,
    pub slot: u64,
    pub nonce: u64,
    pub first_leg: u8,
    pub root_states: Vec<MarginAccountSnapshot>,
    pub maker_states: Vec<crate::state::liquidity::MakerRegistrationPayload>,
    pub legs: Vec<crate::state::liquidity::ExecutedLeg>,
}

fee_route_event!(MarketLaneFilled, market_pending, through: i64, index: i128);
fee_route_event!(LedgerLaneFilled, lane_pending, through: i64, index: i128);

#[event]
pub struct MarketCheckpointed {
    pub venue: Address,
    pub market: Address,
    pub slot: u64,
    pub state: MarketSnapshot,
}

#[event]
pub struct MarketFeesClassified {
    pub venue: Address,
    pub market: Address,
    pub slot: u64,
    pub classified: u128,
    pub amount: u64,
    pub insurance_credit: u64,
    pub ledger: MarketLedgerSnapshot,
}


#[event]
pub struct AccountQualification {
    pub venue: Address,
    pub slot: u64,
    pub safety_epoch: u64,
    pub markets: [MarketSnapshot; 2],
}

#[event]
pub struct AccountFinancialChanged {
    pub venue: Address,
    pub slot: u64,
    pub actor: Address,
    /// 0 withdrawal, 1 transfer, 2 collection, 3 payment, 4 flat netting,
    /// 5 retained fees allocated to insurance, 6 retained fee token withdrawal.
    pub kind: u8,
    pub market_index: u8,
    pub amount: u64,
    pub safety_epoch: u64,
    pub allocated_vault: Option<u64>,
    pub actual_vault: Option<u64>,
    pub roots: Vec<Address>,
    pub root_states: Vec<MarginAccountSnapshot>,
    pub markets: Vec<MarketSnapshot>,
    pub ledgers: Vec<MarketLedgerSnapshot>,
}

#[event]
pub struct AccountBackingChanged {
    pub venue: Address,
    pub slot: u64,
    pub certificate: Address,
    pub state: BackingSnapshot,
    /// Initialization has no summary/root mutation. Every scan emits its ledger
    /// and, on a member step, the exact root whose processed marker changed.
    pub ledger: Option<MarketLedgerSnapshot>,
    pub margin: Option<Address>,
    pub root_state: Option<MarginAccountSnapshot>,
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct BackingSnapshot {
    pub schema_version: u16,
    pub venue: Address,
    pub market_index: u8,
    pub backing_epoch: u64,
    pub count: u64,
    pub next: u64,
    pub complete: bool,
    pub membership: crate::state::accounts::MembershipState,
    pub bump: u8,
}

impl From<&crate::state::accounts::SettlementCertificate> for BackingSnapshot {
    fn from(state: &crate::state::accounts::SettlementCertificate) -> Self {
        Self {
            schema_version: state.schema_version,
            venue: state.venue,
            market_index: state.market_index,
            backing_epoch: state.backing_epoch,
            count: state.count,
            next: state.next,
            complete: state.complete,
            membership: state.membership.clone(),
            bump: state.bump,
        }
    }
}

#[event]
pub struct AccountLiquidated {
    pub venue: Address,
    pub slot: u64,
    pub safety_epoch: u64,
    pub market_index: u8,
    pub lots: u64,
    pub price: u64,
    pub fee: u64,
    pub deficit_before: i128,
    pub deficit_after: i128,
    pub target: Address,
    pub receiver: Address,
    pub target_state: MarginAccountSnapshot,
    pub receiver_state: MarginAccountSnapshot,
    pub markets: Vec<MarketSnapshot>,
    pub ledgers: Vec<MarketLedgerSnapshot>,
}

/// The complete frozen input header; wide derived work is emitted separately.
#[event]
pub struct AccountResolutionFrozen {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub stage: u8,
    pub trigger: Address,
    pub emergency: bool,
    pub count: u64,
    pub registry_hash: [u8; 32],
    pub safety_epoch: u64,
    pub terms_epoch: u64,
    pub config_epochs: [u64; 2],
    pub source_observations: [u64; 2],
    pub source_deadlines: [i64; 2],
    pub prices: [u64; 2],
    pub funding: [i128; 2],
    pub frozen_at: i64,
    pub cash: u64,
    pub pools: [u64; 2],
    pub insurance: [u64; 2],
    pub fees: [u64; 2],
    pub allocated: u64,
    pub gross: [u64; 2],
    pub actual_vault: u64,
    pub markets: [MarketSnapshot; 2],
}

#[event]
pub struct AccountResolutionValued {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub id: u64,
    pub member: Address,
    pub cash: u64,
    pub lots: [i64; 2],
    pub generations: [u64; 2],
    pub claims_scaled: [i128; 2],
    pub collected: u64,
}

#[event]
pub struct AccountResolutionProgress {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub processed_stage: u8,
    pub start: u16,
    pub length: u8,
    pub next_stage: u8,
    pub next_cursor: u16,
    pub evaluation: u8,
    pub clipped_mask: u8,
}

#[event]
pub struct AccountResolutionProposal {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub evaluation: u8,
    pub proposal_hash: [u8; 32],
    pub offset: u16,
    pub bytes: Vec<u8>,
    pub rejected: bool,
    pub next_stage: u8,
}

#[event]
pub struct AccountResolutionRates {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub evaluation: u8,
    pub proposal_hash: [u8; 32],
    /// 1 rejected/reset; 2 exact prescribed clipping; 3 complete verified rates.
    pub outcome: u8,
    pub next_evaluation: u8,
    pub clipped_mask: u8,
    pub budgets: [u64; 2],
    pub insurance_spent: [u64; 2],
}

#[event]
pub struct AccountResolutionPlanned {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub id: u64,
    pub member: Address,
    pub flow_floors: [u64; 2],
    pub cash_floor: u64,
}

#[event]
pub struct AccountResolutionOrder {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub orders: [Vec<u16>; 2],
}

#[event]
pub struct AccountResolutionRounded {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub start: u16,
    pub complete: bool,
    pub required: u64,
    pub sent: u64,
    pub augmentations: u16,
    pub depth: u16,
}

#[event]
pub struct AccountResolutionApplied {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub id: u64,
    pub member: Address,
    pub flows: [u64; 2],
    pub cash_before: u64,
    pub cash_after: u64,
    pub remaining_cash: u64,
    pub applied_cash: u64,
    pub remaining_lots: [i128; 2],
    pub remaining_gross: [u64; 2],
    pub remaining_claims: [i128; 2],
    pub state: MarginAccountSnapshot,
}

#[event]
pub struct AccountResolutionCompleted {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub stage: u8,
    pub mode: u8,
    pub safety_epoch: u64,
    pub cash: u64,
    pub pools: [u64; 2],
    pub insurance: [u64; 2],
    pub fees: [u64; 2],
    pub insurance_spent: [u64; 2],
    pub allocated: u64,
    pub actual_vault: u64,
    pub liability_versions: [u64; 2],
    pub ledger_versions: [u64; 2],
    pub insurance_fee_remainders: [u8; 2],
}

#[event]
pub struct AccountSafetyRecovery {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    /// 0 observe, 1 resolved->custody, 2 explicit candidate reactivation.
    pub kind: u8,
    pub mode: u8,
    pub paused: bool,
    pub safety_epoch: u64,
    pub terms_epoch: u64,
    pub config_epoch: u64,
    pub stage: u8,
    pub recovery_since: i64,
    pub recovery_last: i64,
    pub total_cash: u64,
    pub allocated_vault: u64,
    pub actual_vault: u64,
    pub markets: [MarketSnapshot; 2],
}

#[event]
pub struct AccountRetirementProgress {
    pub venue: Address,
    pub slot: u64,
    pub safety_epoch: u64,
    pub membership_version: u64,
    pub count: u64,
    pub next: u64,
    pub cash: u64,
    pub complete: bool,
    pub membership: crate::state::accounts::MembershipState,
}

#[event]
pub struct AccountsRetired {
    pub venue: Address,
    pub slot: u64,
    pub safety_epoch: u64,
    pub terms_epoch: u64,
    pub count: u64,
    pub total_cash: u64,
    pub allocated_vault: u64,
    pub actual_vault: u64,
}

#[event]
pub struct RetiredReserveWithdrawn {
    pub venue: Address,
    pub slot: u64,
    pub authority: Address,
    pub destination: Address,
    pub market_index: u8,
    pub amount: u64,
    pub insurance: u64,
    pub fees: u64,
    pub fee_remainder: u8,
    pub ledger_version: u64,
    pub allocated_vault: u64,
    pub actual_vault: u64,
}

/// Final authenticated footer for one successful clearing invocation.
#[event]
#[cfg_attr(test, derive(AnchorDeserialize))]
pub struct AccountTransition {
    pub schema_version: u16,
    pub venue: Address,
    pub domain: [u8; 32],
    pub slot: u64,
    pub instruction: [u8; 8],
    pub payload_count: u16,
    pub reads: Vec<crate::scoped_history::ScopedRead>,
    pub writes: Vec<crate::scoped_history::ScopedWrite>,
}

/// Exact financial prefix of the adopted paged plan, distinct from legacy work.
#[event]
pub struct SettlementPlanProgress {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub plan: Address,
    pub stage: u8,
    pub cursor: u64,
    pub count: u64,
    pub adoption_revision: u64,
    pub remaining_cash: u64,
    pub applied_cash: u64,
    pub market_movements: [i128; 2],
    pub gross: [u64; 2],
    pub pools: [u64; 2],
    pub insurance: [u64; 2],
    pub insurance_spent: [u64; 2],
    pub fees: [u64; 2],
    pub ledger_versions: [u64; 2],
    pub liability_versions: [u64; 2],
    pub insurance_fee_remainders: [u8; 2],
    pub allocated: u64,
    pub actual_vault: u64,
    pub resolution_stage: u8,
    pub mode: u8,
    pub paused: bool,
    pub safety_epoch: u64,
}
#[event]
pub struct SettlementMarginApplied {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub ordinal: u64,
    pub id: u64,
    pub member: Address,
    pub cash_before: u64,
    pub claims: [i128; 2],
    pub lots: [i64; 2],
    pub flows: [u64; 2],
    pub state: MarginAccountSnapshot,
}

/// Explicit identity/eligibility change. Monetary balances remain owned by the
/// normal financial events; refunded SOL is rent, never collateral or insurance.
#[event]
pub struct MarginMembershipChanged {
    pub venue: Address,
    pub slot: u64,
    pub margin: Address,
    pub portfolio: Address,
    pub owner: Address,
    pub id: u64,
    pub lifecycle: u8,
    pub activation_generation: u64,
    pub nonce: u64,
    pub state_version: u64,
    pub delegate_epoch: u64,
    pub membership_epoch: u64,
    pub registered_count: u64,
    pub financial_count: u64,
    pub next_id: u64,
    pub refunded_lamports: u64,
}

#[event]
pub struct RecoveryStorageRefunded {
    pub venue: Address,
    pub slot: u64,
    pub allocation: Address,
    pub rent_payer: Address,
    pub original_kind: u8,
    pub register: u32,
    pub page_index: u64,
    pub completed_epoch: u64,
    pub refunded_lamports: u64,
    pub retained_lamports: u64,
}

#[event]
pub struct FrozenPairVerified {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub debtor_id:u64,
    pub winner_id:u64,
    pub mark:u64,
    pub price:u64,
    pub charge:u64,
    pub unpaid_gain_cap:u64,
}

/// Terminal BTC accounting. Each matched lot executes at base_price, except
/// extra_tick_lots which concede one additional tick in the winner's direction.
#[event]
pub struct FrozenBtcReductionVerified {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub debtor_id: u64,
    pub winner_id: u64,
    pub mark: u64,
    pub base_price: u64,
    pub charge: u64,
    pub unpaid_gain_cap: u64,
    pub matched_lots: u64,
    pub extra_tick_lots: u64,
}

#[event]
pub struct FrozenBtcAllocationRow {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub attempt: u64,
    pub ordinal: u64,
    pub debtor_id: u64,
    pub member_id: u64,
    pub shortfall: u64,
    pub eligible: u64,
    pub charge: u64,
    pub matched_lots: u64,
    pub base_price: u64,
    pub extra_tick_lots: u64,
    pub status: u8,
}

/// Debtors in stable ID order followed by their respective winning counterparties.
#[event]
pub struct SharedInventoryVerified {
    pub venue: Address,
    pub epoch: u64,
    pub slot: u64,
    pub members: [u64; 4],
    pub charges: [u64; 2],
    pub eligible: [u64; 2],
    pub prices: [u64; 2],
}

/// Complete frozen obligations and executable schedules for a BTC winner carrying ETH debt.
#[event]
pub struct ForeignCreditorsVerified {
    pub venue: Address,
    pub epoch: u64,
    pub slot: u64,
    /// BTC debtor, flat BTC creditor, cross winner, ETH winner.
    pub members: [u64; 4],
    pub charges: [u64; 2],
    pub eligible: [u64; 2],
    pub matched_lots: [u64; 2],
    pub base_prices: [u64; 2],
    pub extra_tick_lots: [u64; 2],
}

/// Both reductions are final together for this frozen episode.
#[event]
pub struct FrozenJointReductionVerified {
    pub venue: Address,
    pub epoch: u64,
    pub slot: u64,
    pub debtor_id: u64,
    pub winners: [u64; 2],
    pub shares: [u64; 2],
    pub charges: [u64; 2],
    pub eligible: [u64; 2],
    pub matched_lots: [u64; 2],
    pub base_prices: [u64; 2],
    pub extra_tick_lots: [u64; 2],
}

/// Canonical member's two provisional charge schedules. Status 1 commits the entire cohort.
#[event]
pub struct FrozenLinkedAllocationRow {
    pub venue: Address,
    pub slot: u64,
    pub epoch: u64,
    pub attempt: u64,
    pub ordinal: u64,
    pub debtor_id: u64,
    pub member_id: u64,
    pub shares: [u64; 2],
    pub targets: [u64; 2],
    pub eligible: [u64; 2],
    pub charges: [u64; 2],
    pub matched_lots: [u64; 2],
    pub base_prices: [u64; 2],
    pub extra_tick_lots: [u64; 2],
    pub status: u8,
}

/// Original single-lot capacities and verified disjoint fills, in frozen priority order.
#[event]
pub struct InventoryBookVerified {
    pub venue: Address,
    pub epoch:u64,
    pub slot:u64,
    pub total:u64,
    pub capacities:Vec<[u64;2]>,
    pub pairs:Vec<[u64;4]>,
}

/// Frozen per-lot rates, pairable capacities and exact multi-lot fill schedules.
#[event]
pub struct MultiLotBookVerified {
    pub venue: Address,
    pub epoch: u64,
    pub slot: u64,
    pub total: u64,
    pub capacities: Vec<[u64;4]>,
    pub pairs: Vec<[u64;6]>,
}

/// Complete frozen selection before any settlement cash or reserve can move.
#[event]
pub struct RecoverySelectionBound {
    pub venue: Address,
    pub epoch: u64,
    pub search: Address,
    pub schedule: u128,
    pub schedules_checked: u128,
    pub charge_atoms: [u64; 2],
    pub insurance_spent: [u64; 2],
    pub member_ids: [u64; 8],
    pub claim_deltas: [[i64; 2]; 8],
    pub movements: [[i64; 2]; 8],
    pub final_cash: [u64; 8],
    pub slot: u64,
}

#[cfg(feature = "paged-recovery-qualification")]
#[event]
pub struct PagedRecoverySelectionBound {
    pub venue: Address,
    pub epoch: u64,
    pub search: Address,
    pub schedule: u128,
    pub schedules_checked: u128,
    pub charge_atoms: [u64; 2],
    pub insurance_spent: [u64; 2],
    pub member_ids: Vec<u64>,
    pub claim_deltas: Vec<[i64; 2]>,
    pub movements: Vec<[i64; 2]>,
    pub final_cash: Vec<u64>,
    pub slot: u64,
}

/// Protected market-indexed settlement bound to the original frozen pages.
#[event]
pub struct IndexedSettlementBound {
    pub venue: Address,
    pub epoch: u64,
    pub prepared: Address,
    pub selection_ordinal: u64,
    pub verified_plans: u64,
    pub charge_atoms: [u64; 2],
    pub insurance_spent: [u64; 2],
    pub member_ids: Vec<u64>,
    pub claim_deltas: Vec<[i64; 2]>,
    pub movements: Vec<[i64; 2]>,
    pub final_cash: Vec<u64>,
    pub slot: u64,
}

/// One canonical prefix of certified claim reductions. Cash remains frozen.
#[event]
pub struct JointClaimsCopied {
    pub venue: Address,
    pub epoch: u64,
    pub payment: Address,
    pub first: u64,
    pub charge_atoms: [u128; 2],
    pub insurance_spent: [u64; 2],
    pub member_ids: Vec<u64>,
    pub deltas: Vec<[i64; 2]>,
    pub slot: u64,
}

#[event]
pub struct MarketListingRegistered {
    pub venue: Address,
    pub slot: u64,
    pub listing: Address,
    pub symbol_binding: Address,
    pub market_id: u16,
    pub symbol: [u8; 8],
    pub lots_per_unit: u64,
    pub quote_mint: Address,
    pub oracle_publisher: Address,
    pub oracle_feed: Address,
    pub status: u8,
}

#[event]
pub struct ListingIndexChanged {
    pub venue: Address,
    pub slot: u64,
    pub index: Address,
    pub listing: Address,
    pub sources: [Address; 4],
    pub source_sequences: [u64; 4],
    pub sampled_at: i64,
    pub deadline: i64,
    pub reference: u64,
    pub lower: u64,
    pub upper: u64,
}

#[event]
pub struct ListedVenueOpened {
    pub venue: Address,
    pub slot: u64,
    pub safety_epoch: u64,
    pub listing: Address,
    pub market_id: u16,
    pub directory: Address,
    pub directory_bump: u8,
    pub book: Address,
    pub book_bump: u8,
    pub funding: Address,
    pub values: crate::state::accounts::ListedFundingValues,
}

#[event]
pub struct ListedRouteFilled {
    pub venue: Address,
    pub slot: u64,
    pub listing: Address,
    pub trader: Address,
    pub side: u8,
    pub lots: u64,
    pub gross: u64,
    pub fee: u64,
    pub gross_lots: u64,
    pub insurance: u64,
    pub retained_fees: u64,
    pub insurance_carry: u8,
    pub legs: Vec<crate::state::liquidity::ExecutedLeg>,
    pub funding: crate::state::accounts::ListedFundingValues,
    pub inline_markets: Vec<MarketSnapshot>,
}

#[event]
pub struct ListedMarginChanged {
    pub venue: Address,
    pub slot: u64,
    pub margin: Address,
    pub state: MarginAccountSnapshot,
    /// Exact populated directory only (header + occupied records), no empty capacity.
    pub positions: Vec<u8>,
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct ListedCashCheckpoint {
    pub market: u16,
    pub funding: Address,
    pub funding_time: i64,
    pub funding_index_scaled: i128,
}

#[event]
pub struct ListedRouteFundingAccrued {
    pub venue: Address,
    pub slot: u64,
    pub trader: Address,
    pub market: u16,
    pub checkpoints: Vec<ListedCashCheckpoint>,
}

#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct ListedCashPositions {
    pub margin: Address,
    pub positions: Vec<u8>,
}

/// Funding changes on the listed accounts that accompany one funded cash movement.
#[event]
pub struct ListedCashAccrued {
    pub venue: Address,
    pub slot: u64,
    pub checkpoints: Vec<ListedCashCheckpoint>,
    pub roots: Vec<ListedCashPositions>,
}

#[event]
pub struct ListedDefaultFrozen {
    pub venue: Address,
    pub slot: u64,
    pub episode: Address,
    pub bump: u8,
    pub snapshot: crate::state::accounts::ListedDefaultSnapshot,
}

#[event]
pub struct ListedDefaultSettled {
    pub venue: Address,
    pub slot: u64,
    pub episode: Address,
    pub epoch: u64,
    pub safety_epoch: u64,
    pub terms_epoch: u64,
    pub checked_plans: u32,
    pub selected: u8,
    pub member_ids: Vec<u64>,
    pub final_cash: Vec<u64>,
    pub spent: Vec<u64>,
    pub charged: Vec<u64>,
}

#[event]
pub struct BackedClosedClaimsSettled {
    pub venue: Address,
    pub slot: u64,
    pub target_id: u64,
    pub markets: Vec<u16>,
    pub member_ids: Vec<u64>,
    pub final_cash: Vec<u64>,
}
