//! Trusted local impact observations. Role grants attest route completeness.
//! TODO(funding-trust-v2): verify quote snapshots/CPIs and the approved universe's completeness.
use super::*;
use rivalt_v03_core::{
    funding as math,
    routing::{Publication, LOCAL_DEV_RELAXED},
};

const REPORTER: u8 = 1;
pub(crate) const FUNDED_PROFILE: u8 = 2;

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct FundingParameters {
    pub compressed: bool,
    pub impact_atoms: u64,
    pub hourly_cap_bps: u16,
    pub max_deviation_bps: u16,
    pub universe_revision: u64,
    pub makers: Vec<u32>,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct MarketFunding {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub compressed: bool,
    pub impact_atoms: u64,
    pub hourly_cap_bps: u16,
    pub max_deviation_bps: u16,
    pub universe_revision: u64,
    #[max_len(32)]
    pub makers: Vec<u32>,
    pub boundary_price: i128,
    pub boundary_published: i64,
    pub boundary_accepted: i64,
    pub boundary_source: Address,
    pub boundary_sequence: u64,
    pub latest_accepted: i64,
    pub latest_accepted_slot: u64,
}
impl MarketFunding {
    fn schedule(&self) -> math::Schedule {
        let (seconds, max_hold, grace) = if self.compressed {
            (60, 10, 10)
        } else {
            (3600, 60, 120)
        };
        math::Schedule {
            seconds,
            max_hold,
            grace,
            boundary_age: LOCAL_DEV_RELAXED.oracle.seconds as u32,
            cap_bps: self.hourly_cap_bps,
        }
    }
    fn retain(&mut self, risk: &MarketRiskEntry, accepted: i64) {
        self.latest_accepted = accepted;
        if accepted <= risk.next_funding_time {
            self.boundary_price = risk.price;
            self.boundary_published = risk.publish_time;
            self.boundary_accepted = accepted;
            self.boundary_source = risk.source;
            self.boundary_sequence = risk.source_sequence;
        }
    }
    fn boundary(&self) -> Option<math::BoundaryMark> {
        (self.boundary_price > 0).then_some(math::BoundaryMark {
            price: self.boundary_price,
            published_at: self.boundary_published,
            accepted_at: self.boundary_accepted,
        })
    }
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct FundingAccumulator {
    pub version: u8,
    pub bump: u8,
    pub market: Address,
    pub epoch: u64,
    pub sequence: u64,
    pub accepted_at: i64,
    pub last_rate: i128,
    pub integral: i128,
    pub coverage: u32,
    pub observed_slot: u64,
    pub observed_time: i64,
    pub last_digest: [u8; 32],
}
impl FundingAccumulator {
    fn epoch_state(&self, risk: &MarketRiskEntry, cfg: math::Schedule) -> Result<math::Epoch> {
        require!(self.epoch == risk.funding_epoch, Fault::FundingSequence);
        let start = risk
            .next_funding_time
            .checked_sub(i64::from(cfg.seconds))
            .ok_or(Fault::Arithmetic)?;
        let mut e = math::Epoch::empty(
            start,
            math::Index {
                epoch: self.epoch,
                ticks: risk.funding_index,
            },
        )
        .map_err(|_| Fault::Arithmetic)?;
        e.sequence = self.sequence;
        e.last = (self.sequence != 0).then_some(math::Observation {
            accepted_at: self.accepted_at,
            rate: self.last_rate,
        });
        e.observed = math::Accumulation {
            weighted_rate: self.integral,
            covered_seconds: self.coverage,
        };
        Ok(e)
    }
    fn store(&mut self, e: math::Epoch) {
        self.epoch = e.index.epoch;
        self.sequence = e.sequence;
        self.accepted_at = e.last.map_or(0, |p| p.accepted_at);
        self.last_rate = e.last.map_or(0, |p| p.rate);
        self.integral = e.observed.weighted_rate;
        self.coverage = e.observed.covered_seconds;
    }
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType, Clone)]
pub struct ImpactReport {
    pub epoch: u64,
    pub sequence: u64,
    pub observed_slot: u64,
    pub observed_time: i64,
    pub oracle_sequence: u64,
    pub oracle_source: Address,
    pub universe_revision: u64,
    pub impact_atoms: u64,
    pub lots: u64,
    pub bid_depth: u64,
    pub ask_depth: u64,
    pub bid_gross: u64,
    pub ask_gross: u64,
    pub route_digest: [u8; 32],
}

#[derive(Accounts)]
pub struct InitializeFunding {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==0 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id && risk.profile==1 && risk.sequence==0 @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(init,payer=governance,space=8+MarketFunding::INIT_SPACE,seeds=[b"fund",&market.id.to_le_bytes()],bump)]
    pub funding: BorshAccount<MarketFunding>,
    #[account(init,payer=governance,space=8+FundingAccumulator::INIT_SPACE,seeds=[b"fund_acc",&market.id.to_le_bytes()],bump)]
    pub accumulator: BorshAccount<FundingAccumulator>,
    pub system_program: Program<System>,
}

pub(super) fn initialize(ctx: &mut Context<InitializeFunding>, p: FundingParameters) -> Result<()> {
    require!(
        p.impact_atoms > 0
            && p.impact_atoms <= MAX_ATOMS
            && p.hourly_cap_bps <= 10_000
            && p.max_deviation_bps <= 10_000
            && p.universe_revision > 0
            && (1..=32).contains(&p.makers.len())
            && p.makers.windows(2).all(|v| v[0] < v[1]),
        Fault::FundingReport
    );
    let a = &mut ctx.accounts;
    let f = &mut a.funding;
    f.version = VERSION;
    f.bump = ctx.bumps.funding;
    f.market = *a.market.address();
    f.compressed = p.compressed;
    f.impact_atoms = p.impact_atoms;
    f.hourly_cap_bps = p.hourly_cap_bps;
    f.max_deviation_bps = p.max_deviation_bps;
    f.universe_revision = p.universe_revision;
    f.makers = p.makers;
    let acc = &mut a.accumulator;
    acc.version = VERSION;
    acc.bump = ctx.bumps.accumulator;
    acc.market = f.market;
    let now = orders::now()?.time;
    require!(
        now >= 0 && a.risk.funding_index == 0 && a.risk.funding_epoch == 0,
        Fault::FundingSequence
    );
    let seconds = i64::from(f.schedule().seconds);
    a.risk.profile = FUNDED_PROFILE;
    a.risk.next_funding_time = now
        .checked_add(seconds - now % seconds)
        .ok_or(Fault::Arithmetic)?;
    Ok(())
}

#[derive(Accounts)]
pub struct RefreshFundingMark {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,constraint=risk.version==VERSION && risk.profile==FUNDED_PROFILE && risk.domain==*domain.address() && risk.market_id==market.id @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(mut,seeds=[b"fund",&market.id.to_le_bytes()],bump=funding.bump,has_one=market,constraint=funding.version==VERSION @ Fault::Version)]
    pub funding: BorshAccount<MarketFunding>,
    /// CHECK: the shared risk adapter authenticates owner, binding, discriminator, PDA, clocks and confidence.
    #[account(address=market.risk_feed @ Fault::OracleBinding)]
    pub feed: UncheckedAccount,
}
pub(super) fn refresh(ctx: &mut Context<RefreshFundingMark>) -> Result<()> {
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    inputs::refresh_mark(
        &mut a.risk,
        &a.market,
        a.market_state.revision,
        a.feed.account(),
        now,
    )?;
    a.funding.retain(&a.risk, now.time);
    a.funding.latest_accepted_slot = now.slot;
    Ok(())
}

#[derive(Accounts)]
pub struct SamplePremium {
    pub reporter: Signer,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(seeds=[b"role",&domain.id.to_le_bytes(),&market.id.to_le_bytes(),&[REPORTER],reporter.address().as_ref()],bump=role.bump,has_one=domain,
        constraint=role.version==VERSION && role.tag==REPORTER && role.market==market.id && role.key==*reporter.address() && role.enabled==1 @ Fault::Authority)]
    pub role: BorshAccount<Role>,
    #[account(seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,constraint=risk.version==VERSION && risk.profile==FUNDED_PROFILE && risk.domain==*domain.address() && risk.market_id==market.id @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(seeds=[b"fund",&market.id.to_le_bytes()],bump=funding.bump,has_one=market,constraint=funding.version==VERSION @ Fault::Version)]
    pub funding: BorshAccount<MarketFunding>,
    #[account(mut,seeds=[b"fund_acc",&market.id.to_le_bytes()],bump=accumulator.bump,has_one=market,constraint=accumulator.version==VERSION @ Fault::Version)]
    pub accumulator: BorshAccount<FundingAccumulator>,
}

pub(super) fn sample(ctx: &mut Context<SamplePremium>, r: ImpactReport) -> Result<()> {
    let a = &mut ctx.accounts;
    let now = orders::now()?;
    require!(now.time < a.role.expiry, Fault::Authority);
    let risk = &a.risk;
    let f = &a.funding;
    let acc = &mut a.accumulator;
    require!(
        risk.config_revision == a.market_state.revision
            && risk.source == a.market.risk_feed
            && risk.source_sequence > 0,
        Fault::StaleOracle
    );
    require!(
        r.oracle_source == risk.source
            && r.oracle_sequence == risk.source_sequence
            && r.universe_revision == f.universe_revision
            && r.impact_atoms == f.impact_atoms
            && r.route_digest != [0; 32],
        Fault::FundingReport
    );
    require!(now.time < risk.next_funding_time, Fault::FundingDue);
    let cfg = f.schedule();
    let e = acc.epoch_state(risk, cfg)?;
    let observed = Publication {
        slot: r.observed_slot,
        time: r.observed_time,
    };
    let oracle = Publication {
        slot: risk.publish_slot,
        time: risk.publish_time,
    };
    require!(
        observed.within(now, LOCAL_DEV_RELAXED.report)
            && oracle.within(now, LOCAL_DEV_RELAXED.oracle)
            && oracle.within(observed, LOCAL_DEV_RELAXED.report)
            && observed.time >= e.start
            && observed.time >= f.latest_accepted
            && observed.slot >= f.latest_accepted_slot,
        Fault::StaleReport
    );
    require!(
        r.epoch == e.index.epoch
            && r.sequence == e.sequence
            && (acc.last_digest == [0; 32]
                || (observed.slot > acc.observed_slot && observed.time > acc.observed_time)),
        Fault::FundingSequence
    );
    let premium = math::ReportedDepth {
        lots: r.lots,
        bid_depth: r.bid_depth,
        ask_depth: r.ask_depth,
        bid_gross_atoms: r.bid_gross,
        ask_gross_atoms: r.ask_gross,
    }
    .premium(f.impact_atoms, risk.price, f.max_deviation_bps)
    .map_err(|_| Fault::FundingReport)?;
    let next = e
        .sample(cfg, r.epoch, r.sequence, now.time, premium)
        .map_err(|_| Fault::FundingSequence)?;
    acc.store(next);
    acc.observed_slot = observed.slot;
    acc.observed_time = observed.time;
    acc.last_digest = r.route_digest;
    emit!(PremiumSampled {
        schema: VERSION,
        market: a.market.id,
        reporter: *a.reporter.address(),
        epoch: r.epoch,
        sequence: next.sequence,
        accepted_slot: now.slot,
        accepted_time: now.time,
        observed_slot: r.observed_slot,
        observed_time: r.observed_time,
        impact_atoms: r.impact_atoms,
        lots: r.lots,
        bid_gross: r.bid_gross,
        ask_gross: r.ask_gross,
        bid_depth: r.bid_depth,
        ask_depth: r.ask_depth,
        oracle: risk.price,
        source: risk.source,
        source_sequence: risk.source_sequence,
        universe_revision: r.universe_revision,
        digest: r.route_digest,
        rate: premium.rate,
        remainder: premium.remainder,
        denominator: premium.denominator,
        covered: acc.coverage,
        integral: acc.integral
    });
    Ok(())
}

#[derive(Accounts)]
pub struct FinalizeFunding {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=market,constraint=risk.version==VERSION && risk.profile==FUNDED_PROFILE && risk.domain==*domain.address() && risk.market_id==market.id @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
    #[account(mut,seeds=[b"fund",&market.id.to_le_bytes()],bump=funding.bump,has_one=market,constraint=funding.version==VERSION @ Fault::Version)]
    pub funding: BorshAccount<MarketFunding>,
    #[account(mut,seeds=[b"fund_acc",&market.id.to_le_bytes()],bump=accumulator.bump,has_one=market,constraint=accumulator.version==VERSION @ Fault::Version)]
    pub accumulator: BorshAccount<FundingAccumulator>,
}

pub(super) fn finalize(ctx: &mut Context<FinalizeFunding>, epoch: u64) -> Result<()> {
    let a = &mut ctx.accounts;
    let f = &mut a.funding;
    let acc = &mut a.accumulator;
    let r = &mut a.risk;
    let cfg = f.schedule();
    let state = acc.epoch_state(r, cfg)?;
    require!(state.index.epoch == epoch, Fault::FundingSequence);
    let now = orders::now()?;
    let out = state
        .finalize(cfg, epoch, now.time, f.boundary())
        .map_err(|e| match e {
            rivalt_v03_core::Error::Minimum | rivalt_v03_core::Error::Bounds => {
                Fault::FundingBoundary
            }
            _ => Fault::Arithmetic,
        })?;
    let reason = match out.outcome {
        math::Outcome::Covered => 0,
        math::Outcome::InsufficientCoverage => 1,
        math::Outcome::MissingBoundary => 2,
    };
    let before = r.funding_index;
    let boundary = r.next_funding_time;
    acc.store(out.next);
    r.funding_epoch = out.next.index.epoch;
    r.funding_index = out.next.index.ticks;
    r.next_funding_time = boundary
        .checked_add(i64::from(cfg.seconds))
        .ok_or(Fault::Arithmetic)?;
    advance(&mut r.sequence)?;
    emit!(FundingFinalized {
        schema: VERSION,
        market: a.market.id,
        epoch,
        boundary,
        slot: now.slot,
        time: now.time,
        reason,
        observed_price: f.boundary_price,
        published: f.boundary_published,
        accepted: f.boundary_accepted,
        source: f.boundary_source,
        source_sequence: f.boundary_sequence,
        seconds: cfg.seconds,
        cap_bps: cfg.cap_bps,
        coverage: out.observed.covered_seconds,
        integral: out.observed.weighted_rate,
        previous: before,
        increment: out.increment.ticks,
        remainder: out.increment.remainder,
        denominator: out.increment.denominator,
        index: r.funding_index,
        next_boundary: r.next_funding_time,
        risk_sequence: r.sequence
    });
    // A mark received after this boundary can qualify for the following one.
    // During long catch-up, epochs already past without samples have zero coverage.
    let accepted = f.latest_accepted;
    if r.source_sequence > 0 && accepted <= r.next_funding_time {
        f.retain(r, accepted);
    }
    Ok(())
}

#[event]
pub struct PremiumSampled {
    pub schema: u8,
    pub market: u32,
    pub reporter: Address,
    pub epoch: u64,
    pub sequence: u64,
    pub accepted_slot: u64,
    pub accepted_time: i64,
    pub observed_slot: u64,
    pub observed_time: i64,
    pub impact_atoms: u64,
    pub lots: u64,
    pub bid_gross: u64,
    pub ask_gross: u64,
    pub bid_depth: u64,
    pub ask_depth: u64,
    pub oracle: i128,
    pub source: Address,
    pub source_sequence: u64,
    pub universe_revision: u64,
    pub digest: [u8; 32],
    pub rate: i128,
    pub remainder: i128,
    pub denominator: i128,
    pub covered: u32,
    pub integral: i128,
}
#[event]
pub struct FundingFinalized {
    pub schema: u8,
    pub market: u32,
    pub epoch: u64,
    pub boundary: i64,
    pub slot: u64,
    pub time: i64,
    pub reason: u8,
    pub observed_price: i128,
    pub published: i64,
    pub accepted: i64,
    pub source: Address,
    pub source_sequence: u64,
    pub seconds: u32,
    pub cap_bps: u16,
    pub coverage: u32,
    pub integral: i128,
    pub previous: i128,
    pub increment: i128,
    pub remainder: i128,
    pub denominator: i128,
    pub index: i128,
    pub next_boundary: i64,
    pub risk_sequence: u64,
}
