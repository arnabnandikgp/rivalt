//! Fresh v0.3 clearing accounts and explicitly gated local instructions.
use anchor_lang::prelude::*;
use anchor_spl::token::{self, TransferChecked};
use maker_interface::canonical::LiquidityShape;

mod binding;
pub use binding::*;
mod orders;
pub use orders::*;
mod capital;
mod execution;
pub use capital::*;
pub use execution::adl::*;
pub use execution::backstop::*;
pub use execution::collective::*;
pub use execution::cross_session::*;
pub use execution::fee_counter::*;
pub use execution::insurance::*;
#[cfg(feature = "local-unified")]
pub use execution::recovery;
pub use execution::resume::*;
pub use execution::resting::*;
pub use execution::settlement::*;
pub use execution::takeover::*;
mod ticks;
pub use ticks::*;
mod funding;
pub use funding::*;
mod inputs;
pub use inputs::*;
mod makers;
pub mod selection;
pub use makers::*;
mod events;
pub use events::*;
mod state;
pub use state::*;
mod contexts;
pub use contexts::*;

// Coarse local account bytes must never be interpreted as fine-denominated balances.
const _: () = {
    assert!(VERSION as u16 == rivalt_v03_core::routing::SIGNATURE_VERSION);
    assert!((VERSION >= 2) == (rivalt_v03_core::PRICE_QUANTUM == 1_000_000));
};

declare_id!("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");

macro_rules! local_only {
    ($ctx:expr) => {
        require!(
            cfg!(feature = "local-custody") && $ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        )
    };
}

macro_rules! execution_only {
    ($ctx:expr) => {
        require!(
            cfg!(feature = "local-execution") && $ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        )
    };
}

macro_rules! funding_only {
    ($ctx:expr) => {
        require!(
            cfg!(feature = "local-funding-reporter") && $ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        )
    };
}

#[program]
pub mod rivalt_v03_clearing {
    use super::*;

    pub fn activate_local_market(ctx: &mut Context<ActivateMarket>, revision: u64) -> Result<()> {
        require!(cfg!(feature = "local-fills"), Fault::Profile);
        #[cfg(feature = "local-unified")]
        execution::fee_counter::verify_namespace(ctx)?;
        #[cfg(not(feature = "local-unified"))]
        require!(ctx.remaining_accounts()?.is_empty(), Fault::Profile);
        orders::activate(ctx, revision)
    }
    pub fn revise_market_maintenance(
        ctx: &mut Context<ReviseMaintenance>,
        expected_revision: u64,
        maintenance_bps: u16,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-fills") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        inputs::revise_maintenance(ctx, expected_revision, maintenance_bps)
    }
    pub fn execute_best(ctx: &mut Context<ExecuteMarket>, intent: RouteIntent) -> Result<()> {
        require!(cfg!(feature = "local-fills"), Fault::Profile);
        execution::execute(ctx, intent, rivalt_v03_core::routing::OrderKind::Best)
    }
    pub fn enroll_binding(ctx: &mut Context<EnrollBinding>, terms: FirmPublication) -> Result<()> {
        require!(
            cfg!(feature = "local-unified") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        let a = &mut ctx.accounts;
        a.publication.version = VERSION;
        a.publication.bump = ctx.bumps.publication;
        a.publication.lane = *a.lane.address();
        a.publication.owner = *a.owner.address();
        a.publication.replace(terms, a.lane.depth_epoch, 0)
    }
    pub fn publish_binding(
        ctx: &mut Context<PublishBinding>,
        expected: u64,
        terms: FirmPublication,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-unified") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        ctx.accounts
            .publication
            .replace(terms, ctx.accounts.lane.depth_epoch, expected)
    }
    pub fn reprice_binding(
        ctx: &mut Context<ChangeBinding>,
        expected: u64,
        anchor: u64,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-unified") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        ctx.accounts
            .publication
            .reprice(*ctx.accounts.signer.address(), expected, anchor)
    }
    pub fn revoke_binding(ctx: &mut Context<ChangeBinding>, expected: u64) -> Result<()> {
        require!(
            cfg!(feature = "local-unified") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        ctx.accounts
            .publication
            .revoke(*ctx.accounts.signer.address(), expected)
    }
    pub fn execute_best_of_menu(
        ctx: &mut Context<ExecuteMarket>,
        intent: RouteIntent,
        menu: AllocationMenu,
    ) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::execute_menu(ctx, intent, &menu)
    }
    /// Owner-authorized explicit recovery of an ordinary maker's existing inventory.
    pub fn unwind_maker(ctx: &mut Context<ExecuteMarket>, intent: RouteIntent) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::execute(
            ctx,
            intent,
            rivalt_v03_core::routing::OrderKind::MakerUnwind,
        )
    }
    pub fn execute_route(ctx: &mut Context<ExecuteMarket>, intent: RouteIntent) -> Result<()> {
        require!(cfg!(feature = "local-fills"), Fault::Profile);
        execution::execute(ctx, intent, rivalt_v03_core::routing::OrderKind::Explicit)
    }
    pub fn initialize_resting_order(
        ctx: &mut Context<InitializeRestingOrder>,
        id: u64,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-durable-intents") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::resting::initialize(ctx, id)
    }
    pub fn place_resting_order(
        ctx: &mut Context<PlaceRestingOrder>,
        terms: RestingTerms,
        route: RouteIntent,
        revision: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents"), Fault::Profile);
        execution::resting::place(ctx, terms, route, revision, None)
    }
    pub fn cancel_resting_order(
        ctx: &mut Context<CancelRestingOrder>,
        revision: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents"), Fault::Profile);
        execution::resting::cancel(ctx, revision, None)
    }
    pub fn execute_resting_order(
        ctx: &mut Context<ExecuteMarket>,
        id: u64,
        revision: u64,
        lots: u64,
        explicit_lots: Vec<u64>,
    ) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents"), Fault::Profile);
        execution::resting::execute(ctx, id, revision, lots, explicit_lots, false)
    }
    pub fn initialize_order_page(ctx: &mut Context<InitializeOrderPage>, number: u8) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::resting::initialize_page(ctx, number)
    }
    pub fn close_order_page(ctx: &mut Context<CloseOrderPage>) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        require!(ctx.remaining_accounts()?.is_empty(), Fault::ExtraAccount);
        execution::resting::close_page(ctx)
    }
    pub fn place_packed_order(
        ctx: &mut Context<PlaceRestingOrder>,
        terms: RestingTerms,
        route: RouteIntent,
        revision: u64,
        id: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::resting::place(ctx, terms, route, revision, Some(id))
    }
    pub fn cancel_packed_order(
        ctx: &mut Context<CancelRestingOrder>,
        revision: u64,
        id: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::resting::cancel(ctx, revision, Some(id))
    }
    pub fn execute_packed_order(
        ctx: &mut Context<ExecuteMarket>,
        id: u64,
        revision: u64,
        lots: u64,
        explicit_lots: Vec<u64>,
    ) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::resting::execute(ctx, id, revision, lots, explicit_lots, true)
    }
    pub fn collect_loss(ctx: &mut Context<ManageClaim>) -> Result<()> {
        require!(cfg!(feature = "local-settlement"), Fault::Profile);
        execution::settlement::manage(ctx, execution::settlement::Action::Collect)
    }
    pub fn settle_profit(
        ctx: &mut Context<ManageClaim>,
        requested: u64,
        minimum: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-settlement"), Fault::Profile);
        execution::settlement::manage(
            ctx,
            execution::settlement::Action::Pay { requested, minimum },
        )
    }
    pub fn resume_isolated(
        ctx: &mut Context<ResumeIsolated>,
        epoch: u64,
        revision: u64,
        lots: u64,
        insurance_floor: u64,
    ) -> Result<()> {
        #[cfg(feature = "local-recovery")]
        return execution::resume::resume(ctx, epoch, revision, lots, insurance_floor);
        #[cfg(not(feature = "local-recovery"))]
        {
            let _ = (ctx, epoch, revision, lots, insurance_floor);
            Err(Fault::Profile.into())
        }
    }
    pub fn record_default_pending(ctx: &mut Context<RecordDefault>, epoch: u64) -> Result<()> {
        require!(cfg!(feature = "local-settlement"), Fault::Profile);
        execution::settlement::record(ctx, epoch)
    }
    pub fn initialize_insurance_journal(
        ctx: &mut Context<InitializeInsuranceJournal>,
        limit: u64,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-flat-insurance") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::insurance::initialize(ctx, limit)
    }
    pub fn insure_flat_default(
        ctx: &mut Context<InsureFlatDefault>,
        epoch: u64,
        generation: u64,
        record_sequence: u64,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-flat-insurance")
                && (cfg!(feature = "local-recovery-shadow") || ctx.remaining_accounts()?.is_empty()),
            Fault::Profile
        );
        execution::insurance::insure(ctx, epoch, generation, record_sequence)
    }
    pub fn initialize_market_reserves(ctx: &mut Context<InitializeMarketReserves>) -> Result<()> {
        execution_only!(ctx);
        capital::init(ctx)
    }
    pub fn initialize_fee_counter(
        ctx: &mut Context<InitializeFeeCounter>,
        shard: u8,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-unified") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::fee_counter::open(ctx, shard)
    }

    pub fn sweep_fees(ctx: &mut Context<SweepFees>) -> Result<()> {
        require!(cfg!(feature = "local-settlement"), Fault::Profile);
        #[cfg(feature = "local-unified")]
        execution::fee_counter::fold(ctx)?;
        #[cfg(not(feature = "local-unified"))]
        require!(ctx.remaining_accounts()?.is_empty(), Fault::Profile);
        capital::sweep(ctx)
    }
    pub fn top_up_insurance(ctx: &mut Context<TopUpInsurance>, amount: u64) -> Result<()> {
        execution_only!(ctx);
        capital::top_up(ctx, amount)
    }
    pub fn configure_risk_layout(
        ctx: &mut Context<ConfigureRiskLayout>,
        tick_width: u64,
        shards: u16,
        cohort_base_cap: u64,
    ) -> Result<()> {
        #[cfg(not(feature = "local-recovery-shadow"))]
        execution_only!(ctx);
        ticks::configure(ctx, tick_width, shards, cohort_base_cap)?;
        #[cfg(feature = "local-recovery-shadow")]
        execution::shadow::initialize(ctx)?;
        Ok(())
    }
    pub fn prepare_directory_root(
        ctx: &mut Context<PrepareDirectoryRoot>,
        side: u8,
        shard: u16,
    ) -> Result<()> {
        execution_only!(ctx);
        ticks::root(ctx, side, shard)
    }
    pub fn prepare_directory_child(
        ctx: &mut Context<PrepareDirectoryChild>,
        level: u8,
        prefix: u64,
    ) -> Result<()> {
        execution_only!(ctx);
        ticks::child(ctx, level, prefix)
    }
    pub fn prepare_tick_page(ctx: &mut Context<PrepareTickPage>, page_id: i64) -> Result<()> {
        execution_only!(ctx);
        ticks::page(ctx, page_id)
    }
    pub fn prepare_position_record(ctx: &mut Context<PreparePositionRecord>) -> Result<()> {
        execution_only!(ctx);
        ticks::prepare_position(ctx)
    }
    pub fn prepare_cross_record(ctx: &mut Context<PrepareCrossRecord>) -> Result<()> {
        execution_only!(ctx);
        ticks::prepare_cross(ctx)
    }
    pub fn initialize_signing_domain(
        ctx: &mut Context<InitializeSigningDomain>,
        genesis: [u8; 32],
    ) -> Result<()> {
        execution_only!(ctx);
        require!(genesis != [0; 32], Fault::Domain);
        let binding = &mut ctx.accounts.signing;
        binding.version = VERSION;
        binding.bump = ctx.bumps.signing;
        binding.domain = *ctx.accounts.domain.address();
        binding.genesis = genesis;
        binding.signature_version = rivalt_v03_core::routing::SIGNATURE_VERSION;
        Ok(())
    }
    pub fn initialize_funding(
        ctx: &mut Context<InitializeFunding>,
        params: FundingParameters,
    ) -> Result<()> {
        funding_only!(ctx);
        funding::initialize(ctx, params)
    }
    pub fn refresh_funding_mark(ctx: &mut Context<RefreshFundingMark>) -> Result<()> {
        funding_only!(ctx);
        funding::refresh(ctx)
    }
    pub fn sample_premium(ctx: &mut Context<SamplePremium>, report: ImpactReport) -> Result<()> {
        funding_only!(ctx);
        funding::sample(ctx, report)
    }
    pub fn finalize_funding(ctx: &mut Context<FinalizeFunding>, epoch: u64) -> Result<()> {
        funding_only!(ctx);
        funding::finalize(ctx, epoch)
    }
    pub fn initialize_local_risk(
        ctx: &mut Context<InitializeRisk>,
        confidence_bps: u16,
    ) -> Result<()> {
        execution_only!(ctx);
        require!(cfg!(feature = "local-oracle"), Fault::Profile);
        inputs::initialize(ctx, confidence_bps)
    }
    pub fn refresh_risk_snapshot(ctx: &mut Context<RefreshRisk>) -> Result<()> {
        execution_only!(ctx);
        require!(cfg!(feature = "local-oracle"), Fault::Profile);
        inputs::refresh(ctx)
    }

    pub fn initialize_exposure_budget(
        ctx: &mut Context<CreateExposureBudget>,
        maximum: u64,
        maker_stress_bps: u16,
    ) -> Result<()> {
        execution_only!(ctx);
        require!(maximum > 0 && maker_stress_bps <= 10_000, Fault::Capacity);
        let budget = &mut ctx.accounts.budget;
        budget.version = VERSION;
        budget.bump = ctx.bumps.budget;
        budget.market = *ctx.accounts.market.address();
        budget.maximum = maximum;
        budget.maker_stress_bps = maker_stress_bps;
        budget.risk_revision = 1;
        budget.sequence = 1;
        Ok(())
    }

    pub fn configure_exposure_budget(
        ctx: &mut Context<ConfigureExposureBudget>,
        expected_revision: u64,
        maximum: u64,
        maker_stress_bps: u16,
    ) -> Result<()> {
        execution_only!(ctx);
        let budget = &mut ctx.accounts.budget;
        require!(
            budget.risk_revision == expected_revision
                && maximum >= budget.assigned
                && maker_stress_bps <= 10_000,
            Fault::Capacity
        );
        budget.maximum = maximum;
        budget.maker_stress_bps = maker_stress_bps;
        advance(&mut budget.risk_revision)?;
        advance(&mut budget.sequence)
    }

    pub fn prepare_trader_residual(ctx: &mut Context<PrepareTraderResidual>) -> Result<()> {
        require!(
            cfg!(feature = "local-individual-takeover") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::takeover::prepare(ctx)
    }

    pub fn liquidate_isolated(ctx: &mut Context<TakeIsolated>, guard: TakeoverGuard) -> Result<()> {
        require!(cfg!(feature = "local-individual-takeover"), Fault::Profile);
        execution::takeover::take(ctx, guard)
    }

    pub fn liquidate_isolated_insured(
        ctx: &mut Context<InsuredTakeIsolated>,
        guard: TakeoverGuard,
    ) -> Result<()> {
        require!(cfg!(feature = "local-insured-takeover"), Fault::Profile);
        execution::takeover::take_insured(ctx, guard)
    }

    pub fn liquidate_committed_lane(
        ctx: &mut Context<TakeCommittedLane>,
        guard: TakeoverGuard,
    ) -> Result<()> {
        require!(cfg!(feature = "local-exact-lane-cash"), Fault::Profile);
        execution::takeover::take_committed(ctx, guard)
    }
    pub fn liquidate_committed_lane_insured(
        ctx: &mut Context<InsuredTakeCommittedLane>,
        guard: TakeoverGuard,
    ) -> Result<()> {
        require!(cfg!(feature = "local-exact-lane-cash"), Fault::Profile);
        execution::takeover::take_committed_insured(ctx, guard)
    }

    pub fn liquidate_cohort(
        ctx: &mut Context<CloseCohort>,
        origin: ReceiptKey,
        policy_revision: u64,
        receiver_sequence: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-collective-receipts"), Fault::Profile);
        execution::collective::close(ctx, origin, policy_revision, receiver_sequence)
    }

    pub fn materialize_receipt(ctx: &mut Context<MaterializeReceipt>) -> Result<()> {
        require!(cfg!(feature = "local-collective-receipts"), Fault::Profile);
        execution::collective::materialize(ctx)
    }

    pub fn finalize_receipt(ctx: &mut Context<FinalizeReceipt>) -> Result<()> {
        require!(cfg!(feature = "local-collective-receipts"), Fault::Profile);
        execution::collective::finalize(ctx)
    }

    pub fn authorize_emergency_adl(
        ctx: &mut Context<AuthorizeAdl>,
        nonce: u64,
        keeper: Address,
        expires_at: i64,
        report_digest: [u8; 32],
        named_backstop: Option<Address>,
    ) -> Result<()> {
        require!(cfg!(feature = "local-emergency-adl"), Fault::Profile);
        execution::adl::authorize(
            ctx,
            nonce,
            keeper,
            expires_at,
            report_digest,
            named_backstop,
        )
    }

    pub fn adl_pair(ctx: &mut Context<ExecuteAdlPair>, guard: AdlPairGuard) -> Result<()> {
        require!(cfg!(feature = "local-emergency-adl"), Fault::Profile);
        execution::adl::pair(ctx, guard)
    }

    pub fn begin_cross_liquidation(
        ctx: &mut Context<BeginCrossLiquidation>,
        session_id: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-cross-sessions"), Fault::Profile);
        execution::cross_session::begin(ctx, session_id)
    }
    pub fn liquidate_cross_leg(
        ctx: &mut Context<TakeCrossLeg>,
        step: u64,
        margin_sequence: u64,
        receiver_sequence: u64,
        max_lots: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-cross-sessions"), Fault::Profile);
        execution::cross_session::take(ctx, step, margin_sequence, receiver_sequence, max_lots)
    }
    pub fn record_cross_deficit(
        ctx: &mut Context<ManageCrossLiquidation>,
        step: u64,
        margin_sequence: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-cross-sessions"), Fault::Profile);
        execution::cross_session::record_debtor_markets(ctx, step, margin_sequence)
    }
    pub fn collect_cross_debt(
        ctx: &mut Context<CollectCrossDebt>,
        step: u64,
        margin_sequence: u64,
        market: u32,
    ) -> Result<()> {
        require!(cfg!(feature = "local-cross-sessions"), Fault::Profile);
        execution::cross_session::collect(ctx, step, margin_sequence, market)
    }
    pub fn finish_cross_liquidation(
        ctx: &mut Context<ManageCrossLiquidation>,
        step: u64,
        margin_sequence: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-cross-sessions"), Fault::Profile);
        execution::cross_session::finish(ctx, step, margin_sequence)
    }
    pub fn enter_default_recovery(ctx: &mut Context<EnterDefaultRecovery>) -> Result<()> {
        require!(cfg!(feature = "local-emergency-adl"), Fault::Profile);
        execution::adl::enter_recovery(ctx)
    }

    pub fn register_backstop(
        ctx: &mut Context<RegisterBackstop>,
        id: u32,
        amount: u64,
        max_abs_base: u64,
        stress_atoms: u64,
        cooldown_seconds: i64,
    ) -> Result<()> {
        require!(
            cfg!(feature = "local-backstop-capital") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::backstop::register(
            ctx,
            id,
            amount,
            max_abs_base,
            stress_atoms,
            cooldown_seconds,
        )
    }
    pub fn request_backstop_exit(ctx: &mut Context<RequestBackstopExit>) -> Result<()> {
        require!(
            cfg!(feature = "local-backstop-capital") && ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        );
        execution::backstop::request_exit(ctx)
    }
    pub fn release_backstop(ctx: &mut Context<ReleaseBackstop>) -> Result<()> {
        require!(cfg!(feature = "local-backstop-capital"), Fault::Profile);
        execution::backstop::release(ctx)
    }
    pub fn register_maker(
        ctx: &mut Context<EnrollMaker>,
        id: u32,
        approved_hash: [u8; 32],
    ) -> Result<()> {
        execution_only!(ctx);
        makers::enroll(ctx, id, approved_hash)
    }
    pub fn open_maker_lane(
        ctx: &mut Context<OpenMakerLane>,
        amount: u64,
        base_limit: u64,
    ) -> Result<()> {
        execution_only!(ctx);
        makers::open(ctx, amount, base_limit)
    }
    pub fn manage_maker_lane(
        ctx: &mut Context<ManageMakerLane>,
        expected_epoch: u64,
        expected_depth: u64,
        shape: LiquidityShape,
        updater: Address,
        expiry: u64,
    ) -> Result<()> {
        execution_only!(ctx);
        makers::manage(ctx, expected_epoch, expected_depth, shape, updater, expiry)
    }
    pub fn retire_maker_lane(ctx: &mut Context<RetireLane>) -> Result<()> {
        require!(cfg!(feature = "local-execution"), Fault::Profile);
        makers::retire(ctx, false)
    }
    /// End a flat maker's capital commitment and preserve its unpaid claim.
    pub fn release_flat_maker_capital(ctx: &mut Context<RetireLane>) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        makers::retire(ctx, true)
    }
    /// Move whole funded atoms between an ordinary maker root and its active isolated lane.
    pub fn adjust_maker_capital(
        ctx: &mut Context<AdjustMakerCapital>,
        amount: u64,
        to_lane: bool,
        expected_margin_sequence: u64,
        expected_record_sequence: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-unified"), Fault::Profile);
        execution::withdrawal::maker(
            ctx,
            amount,
            to_lane,
            expected_margin_sequence,
            expected_record_sequence,
        )
    }
    pub fn retire_maker(ctx: &mut Context<RetireMaker>) -> Result<()> {
        execution_only!(ctx);
        makers::retire_root(ctx)
    }

    pub fn initialize_protocol(ctx: &mut Context<InitProtocol>) -> Result<()> {
        local_only!(ctx);
        let pc = &mut ctx.accounts.protocol;
        pc.version = VERSION;
        pc.bump = ctx.bumps.protocol;
        pc.governance = *ctx.accounts.governance.address();
        Ok(())
    }

    pub fn initialize_domain(ctx: &mut Context<InitDomain>, id: u16) -> Result<()> {
        local_only!(ctx);
        require!(id == 0, Fault::Domain);
        let d = &mut ctx.accounts.domain;
        d.version = VERSION;
        d.bump = ctx.bumps.domain;
        d.id = id;
        d.mint = *ctx.accounts.mint.address();
        d.vault = *ctx.accounts.vault.address();
        d.vault_bump = ctx.bumps.vault;
        d.signer_bump = ctx.bumps.vault_authority;
        let ledger = &mut ctx.accounts.ledger;
        ledger.version = CASH_VERSION;
        ledger.bump = ctx.bumps.ledger;
        ledger.domain = *d.address();
        Ok(())
    }

    pub fn list_market(ctx: &mut Context<ListMarket>, id: u32, cross_eligible: u8) -> Result<()> {
        local_only!(ctx);
        let domain = &mut ctx.accounts.domain;
        require!(
            id == domain.next_market && cross_eligible <= 1,
            Fault::Market
        );
        domain.next_market = id.checked_add(1).ok_or(Fault::Arithmetic)?;
        let market = &mut ctx.accounts.market;
        market.version = VERSION;
        market.bump = ctx.bumps.market;
        market.domain = *domain.address();
        market.id = id;
        market.cross_eligible = cross_eligible;
        let state = &mut ctx.accounts.market_state;
        state.version = VERSION;
        state.bump = ctx.bumps.market_state;
        state.market = *market.address();
        state.revision = 1;
        Ok(())
    }

    pub fn configure_market(
        ctx: &mut Context<GovernMarket>,
        revision: u64,
        risk_feed: Address,
        initial_bps: u16,
        maintenance_bps: u16,
    ) -> Result<()> {
        local_only!(ctx);
        let state = &mut ctx.accounts.market_state;
        require!(
            state.status == 0 && state.revision == revision,
            Fault::Market
        );
        require!(
            risk_feed != Address::default()
                && initial_bps <= 10_000
                && maintenance_bps < 10_000
                && maintenance_bps <= initial_bps,
            Fault::Market
        );
        let market = &mut ctx.accounts.market;
        market.risk_feed = risk_feed;
        market.initial_bps = initial_bps;
        market.maintenance_bps = maintenance_bps;
        advance(&mut state.revision)
    }

    pub fn set_market_status(
        ctx: &mut Context<GovernMarket>,
        revision: u64,
        status: u8,
    ) -> Result<()> {
        local_only!(ctx);
        let state = &mut ctx.accounts.market_state;
        require!(
            ((state.status <= 1 && status <= 1 && status != state.status)
                || (state.status == 2 && status == 3))
                && state.revision == revision,
            Fault::Market
        );
        state.status = status;
        advance(&mut state.revision)
    }

    pub fn grant_role(
        ctx: &mut Context<GrantRole>,
        tag: u8,
        key: Address,
        expiry: i64,
    ) -> Result<()> {
        local_only!(ctx);
        require!(
            (1..=3).contains(&tag)
                && key != Address::default()
                && expiry > Clock::get()?.unix_timestamp,
            Fault::Authority
        );
        let role = &mut ctx.accounts.role;
        role.version = VERSION;
        role.bump = ctx.bumps.role;
        role.domain = *ctx.accounts.domain.address();
        role.market = ctx.accounts.market.id;
        role.tag = tag;
        role.key = key;
        role.expiry = expiry;
        role.enabled = 1;
        Ok(())
    }

    pub fn update_role(ctx: &mut Context<UpdateRole>, expiry: i64) -> Result<()> {
        local_only!(ctx);
        require!(
            expiry == 0 || expiry > Clock::get()?.unix_timestamp,
            Fault::Authority
        );
        ctx.accounts.role.expiry = expiry;
        ctx.accounts.role.enabled = u8::from(expiry != 0);
        Ok(())
    }

    pub fn create_margin(ctx: &mut Context<CreateMargin>, id: u32, mode: u8) -> Result<()> {
        local_only!(ctx);
        require!(mode <= 1, Fault::Mode);
        let m = &mut ctx.accounts.margin;
        m.version = VERSION;
        m.bump = ctx.bumps.margin;
        m.domain = *ctx.accounts.domain.address();
        m.owner = *ctx.accounts.owner.address();
        m.id = id;
        m.mode = mode;
        m.kind = 0; // Trader. Maker/backstop require separately authorized registration.
        m.home_shard = 0;
        m.sequence = 1;
        Ok(())
    }

    pub fn set_delegate(
        ctx: &mut Context<OwnerMargin>,
        key: Address,
        expiry: i64,
        flags: u8,
    ) -> Result<()> {
        local_only!(ctx);
        let m = &mut ctx.accounts.margin;
        let mut allowed = if cfg!(feature = "local-settlement") { 7 } else { 3 };
        if cfg!(feature = "local-unified") && m.kind == 1 {
            allowed |= MAKER_UNWIND_DELEGATE;
        }
        require!(
            (flags == 0 && key == Address::default() && expiry == 0)
                || (flags != 0 && flags & !allowed == 0
                    && key != Address::default()
                    && expiry > Clock::get()?.unix_timestamp),
            Fault::Authority
        );
        m.delegate = key;
        m.delegate_expiry = expiry;
        m.delegate_flags = flags;
        advance(&mut m.sequence)
    }

    pub fn attach_cross_market(ctx: &mut Context<CrossMarket>) -> Result<()> {
        local_only!(ctx);
        let m = &mut ctx.accounts.margin;
        let id = ctx.accounts.market.id;
        require!(m.active_session() == 0, Fault::LiquidationSession);
        require!(m.slots.len() < CAPACITY, Fault::Capacity);
        let offset = m
            .slots
            .binary_search_by_key(&id, |slot| slot.market)
            .err()
            .ok_or(Fault::Market)?;
        m.slots.insert(
            offset,
            Slot {
                market: id,
                generation: 1,
                ..Slot::default()
            },
        );
        advance(&mut m.sequence)
    }

    pub fn create_isolated_position(ctx: &mut Context<CreateIsolated>, sub_id: u16) -> Result<()> {
        local_only!(ctx);
        let m = &mut ctx.accounts.margin;
        m.children = m.children.checked_add(1).ok_or(Fault::Capacity)?;
        advance(&mut m.sequence)?;
        let ip = &mut ctx.accounts.position;
        ip.version = VERSION;
        ip.bump = ctx.bumps.position;
        ip.margin = *m.address();
        ip.sub_id = sub_id;
        ip.core.market = ctx.accounts.market.id;
        ip.core.generation = 1;
        Ok(())
    }

    pub fn deposit(ctx: &mut Context<Cash>, amount: u64) -> Result<()> {
        local_only!(ctx);
        cash_transfer(ctx, amount, false)
    }
    pub fn withdraw(ctx: &mut Context<Cash>, amount: u64) -> Result<()> {
        require!(
            ctx.accounts.margin.active_session() == 0,
            Fault::LiquidationSession
        );
        if ctx.accounts.margin.clear() {
            local_only!(ctx);
        } else {
            require!(cfg!(feature = "local-fills"), Fault::Obligation);
            execution::withdrawal::cross(ctx, amount)?;
        }
        cash_transfer(ctx, amount, true)
    }

    pub fn release_position_cash(
        ctx: &mut Context<ReleasePositionCash>,
        amount: u64,
    ) -> Result<()> {
        require!(cfg!(feature = "local-fills"), Fault::Profile);
        execution::withdrawal::isolated(ctx, amount)
    }

    pub fn move_isolated_cash(
        ctx: &mut Context<OwnerIsolated>,
        amount: u64,
        to_position: bool,
    ) -> Result<()> {
        local_only!(ctx);
        let m = &mut ctx.accounts.margin;
        let ip = &mut ctx.accounts.position;
        require!(m.clear() && ip.core.clear(), Fault::Obligation);
        if to_position {
            move_atoms(&mut m.cash, &mut ip.cash, amount)?;
        } else {
            move_atoms(&mut ip.cash, &mut m.cash, amount)?;
        }
        advance(&mut m.sequence)?;
        let (source, dest, after_source, after_dest) = if to_position {
            (*m.address(), *ip.address(), m.cash, ip.cash)
        } else {
            (*ip.address(), *m.address(), ip.cash, m.cash)
        };
        record_movement(
            2,
            m.domain,
            m.owner,
            source,
            dest,
            amount,
            after_source,
            after_dest,
            m.sequence,
        )
    }

    pub fn transfer_internal_cash(ctx: &mut Context<InternalTransfer>, amount: u64) -> Result<()> {
        local_only!(ctx);
        let source = &mut ctx.accounts.source;
        let destination = &mut ctx.accounts.destination;
        require!(source.clear(), Fault::Obligation);
        move_atoms(&mut source.cash, &mut destination.cash, amount)?;
        advance(&mut source.sequence)?;
        advance(&mut destination.sequence)?;
        record_movement(
            3,
            source.domain,
            source.owner,
            *source.address(),
            *destination.address(),
            amount,
            source.cash,
            destination.cash,
            source.sequence,
        )
    }

    pub fn close_isolated_position(ctx: &mut Context<OwnerIsolated>) -> Result<()> {
        local_only!(ctx);
        let ip = &mut ctx.accounts.position;
        require!(ip.cash == 0 && ip.core.clear(), Fault::Obligation);
        let m = &mut ctx.accounts.margin;
        m.children = m.children.checked_sub(1).ok_or(Fault::Arithmetic)?;
        ip.closed = 1;
        advance(&mut ip.core.generation)?;
        advance(&mut m.sequence)
    }

    pub fn close_empty_margin(ctx: &mut Context<OwnerMargin>) -> Result<()> {
        local_only!(ctx);
        let m = &mut ctx.accounts.margin;
        require!(
            m.kind == 0 && m.clear() && m.cash == 0 && m.children == 0,
            Fault::Obligation
        );
        m.closed = 1;
        advance(&mut m.sequence)
    }
}

fn advance(value: &mut u64) -> Result<()> {
    *value = value.checked_add(1).ok_or(Fault::Arithmetic)?;
    Ok(())
}

fn move_atoms(from: &mut u64, to: &mut u64, amount: u64) -> Result<()> {
    let (left, right) =
        rivalt_v03_core::settlement::move_funded(*from, *to, amount).map_err(|_| Fault::Amount)?;
    *from = left;
    *to = right;
    Ok(())
}

fn cash_transfer(ctx: &mut Context<Cash>, amount: u64, withdraw: bool) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(amount > 0 && amount <= MAX_ATOMS, Fault::Amount);
    let before = a.vault.amount();
    require!(before >= a.ledger.allocated()?, Fault::Backing);
    let (cash, total, expected) = rivalt_v03_core::settlement::external_cash(
        a.margin.cash,
        a.ledger.active_atoms,
        before,
        amount,
        withdraw,
    )
    .map_err(|_| Fault::Amount)?;
    let required = total
        .checked_add(a.ledger.fee_atoms)
        .and_then(|v| v.checked_add(a.ledger.settlement_atoms))
        .filter(|v| *v <= MAX_ATOMS)
        .ok_or(Fault::Backing)?;
    if withdraw {
        let id = a.domain.id.to_le_bytes();
        let bump = [a.domain.signer_bump];
        let seeds: &[&[u8]] = &[b"vault_auth", &id, &[0, 0], &bump];
        token::transfer_checked(
            CpiContext::new_with_signer(
                a.token_program.address(),
                TransferChecked {
                    from: a.vault.try_to_cpi_handle_mut()?,
                    to: a.wallet.try_to_cpi_handle_mut()?,
                    mint: a.mint.to_cpi_handle(),
                    authority: a.vault_authority.to_cpi_handle(),
                },
                &[seeds],
            ),
            amount,
            6,
        )?;
    } else {
        token::transfer_checked(
            CpiContext::new(
                a.token_program.address(),
                TransferChecked {
                    from: a.wallet.try_to_cpi_handle_mut()?,
                    to: a.vault.try_to_cpi_handle_mut()?,
                    mint: a.mint.to_cpi_handle(),
                    authority: a.owner.to_cpi_handle(),
                },
            ),
            amount,
            6,
        )?;
    }
    a.vault.revalidate_after_cpi()?;
    a.wallet.revalidate_after_cpi()?;
    require!(
        a.vault.amount() == expected && expected >= required,
        Fault::Backing
    );
    a.ledger.active_atoms = total;
    a.margin.cash = cash;
    advance(&mut a.ledger.sequence)?;
    advance(&mut a.margin.sequence)?;
    let (source, dest, src_cash, dst_cash) = if withdraw {
        (
            *a.margin.address(),
            *a.wallet.address(),
            cash,
            a.wallet.amount(),
        )
    } else {
        (
            *a.wallet.address(),
            *a.margin.address(),
            a.wallet.amount(),
            cash,
        )
    };
    record_movement(
        u8::from(withdraw),
        *a.domain.address(),
        *a.owner.address(),
        source,
        dest,
        amount,
        src_cash,
        dst_cash,
        a.margin.sequence,
    )
}

#[error_code]
pub enum Fault {
    Profile,
    Authority,
    Domain,
    Mint,
    Version,
    Inactive,
    Mode,
    Market,
    Alias,
    Amount,
    Arithmetic,
    Capacity,
    Obligation,
    Backing,
    MakerBinding,
    MakerUpgrade,
    OracleBinding,
    OracleConfidence,
    StaleOracle,
    FundingDue,
    DefaultRestricted,
    RiskLayout,
    MissingPreparedPage,
    StaleMembership,
    CohortFull,
    SignedOrder,
    QuoteUnavailable,
    IncompletePortfolio,
    ExtraAccount,
    FundingReport,
    StaleReport,
    FundingSequence,
    FundingBoundary,
    NoVerifiedDeficit,
    DefaultEpoch,
    InsufficientFundedPool,
    DefaultEvidenceRequired,
    InsuranceLimit,
    BackstopNotice,
    NotLiquidatable,
    IneligibleAdlPair,
    OrdinaryTakeoverAvailable,
    LiquidationSession,
    CrossDefaultRequired,
}
