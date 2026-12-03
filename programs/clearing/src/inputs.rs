use super::*;
use anchor_lang::AccountDeserialize;
use rivalt_v03_core::routing::{Publication, LOCAL_DEV_RELAXED};
use rivalt_v03_test_oracle::{LocalMark, ID as TEST_ORACLE};

/// Per-domain chain binding is immutable. The SDK checks this against getGenesisHash.
#[account(borsh)]
#[derive(InitSpace)]
pub struct OrderSigningDomain {
    pub version: u8,
    pub bump: u8,
    pub domain: Address,
    pub genesis: [u8; 32],
    pub signature_version: u16,
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct MarketRiskEntry {
    pub version: u8,
    pub bump: u8,
    pub profile: u8,
    pub domain: Address,
    pub market: Address,
    pub market_id: u32,
    pub source: Address,
    pub source_sequence: u64,
    pub publish_slot: u64,
    pub publish_time: i64,
    pub price: i128,
    pub confidence: u128,
    pub confidence_bps: u16,
    pub config_revision: u64,
    pub initial_bps: u16,
    pub maintenance_bps: u16,
    pub funding_index: i128,
    pub funding_epoch: u64,
    pub next_funding_time: i64,
    pub settlement_status: u8,
    pub risk_policy_version: u64,
    pub default_epoch: u64,
    pub sequence: u64,
    #[cfg(feature = "local-cross-sessions")]
    pub cross_holds: u32,
    #[cfg(feature = "local-cross-sessions")]
    pub isolated_default: bool,
}
impl MarketRiskEntry {
    pub(crate) fn has_isolated_default(&self) -> bool {
        #[cfg(feature = "local-cross-sessions")]
        {
            self.isolated_default
        }
        #[cfg(not(feature = "local-cross-sessions"))]
        {
            self.settlement_status != 0
        }
    }
    pub(crate) fn mark_isolated_default(&mut self) {
        #[cfg(feature = "local-cross-sessions")]
        {
            self.isolated_default = true;
        }
    }
    pub(crate) fn change_cross_hold(&mut self, add: bool) -> Result<()> {
        #[cfg(feature = "local-cross-sessions")]
        {
            self.cross_holds = if add {
                self.cross_holds.checked_add(1)
            } else {
                self.cross_holds.checked_sub(1)
            }
            .ok_or(Fault::Arithmetic)?;
            if self.settlement_status == 0 && add {
                self.settlement_status = 1;
                advance(&mut self.default_epoch)?;
                advance(&mut self.risk_policy_version)?;
            } else if self.cross_holds == 0 && !self.isolated_default && !add {
                require!(self.settlement_status == 1, Fault::DefaultEpoch);
                self.settlement_status = 0;
                advance(&mut self.risk_policy_version)?;
            }
            advance(&mut self.sequence)?;
        }
        #[cfg(not(feature = "local-cross-sessions"))]
        {
            let _ = add;
            return Err(Fault::Profile.into());
        }
        #[allow(unreachable_code)]
        Ok(())
    }
    /// Recovery preserves the detecting case's epoch and advances its policy revision once.
    pub(crate) fn accepts_evidence_revision(&self, original: u64) -> bool {
        match self.settlement_status {
            1 => self.risk_policy_version == original,
            2 if cfg!(feature = "local-emergency-adl") => {
                original.checked_add(1) == Some(self.risk_policy_version)
            }
            _ => false,
        }
    }

    pub fn ordinary_snapshot(
        &self,
        now: Publication,
        revision: u64,
    ) -> Result<rivalt_v03_core::risk::Snapshot> {
        require!(self.settlement_status == 0, Fault::DefaultRestricted);
        self.current_snapshot(now, revision)
    }

    pub fn current_snapshot(
        &self,
        now: Publication,
        revision: u64,
    ) -> Result<rivalt_v03_core::risk::Snapshot> {
        require!(self.version == VERSION, Fault::Version);
        require!(
            (self.profile == 1
                || (cfg!(feature = "local-funding-reporter")
                    && self.profile == funding::FUNDED_PROFILE))
                && self.sequence > 0
                && self.config_revision == revision,
            Fault::StaleOracle
        );
        require!(
            Publication {
                slot: self.publish_slot,
                time: self.publish_time
            }
            .within(now, LOCAL_DEV_RELAXED.oracle),
            Fault::StaleOracle
        );
        require!(now.time < self.next_funding_time, Fault::FundingDue);
        require!(
            (self.settlement_status <= 1
                || (cfg!(feature = "local-emergency-adl") && self.settlement_status == 2))
                && self.risk_policy_version > 0
                && (self.settlement_status == 0 || self.default_epoch > 0),
            Fault::DefaultRestricted
        );
        let snapshot = rivalt_v03_core::risk::Snapshot {
            price: self
                .price
                .checked_mul(rivalt_v03_core::PRICE_QUANTUM)
                .ok_or(Fault::Arithmetic)?,
            index: self.funding_index,
            initial_bps: self.initial_bps.into(),
            maintenance_bps: self.maintenance_bps.into(),
        };
        snapshot.validate().map_err(|_| Fault::Market.into())
    }
}

#[derive(Accounts)]
pub struct ReviseMaintenance {
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(mut,seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(mut,seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION && market_state.status==2 @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,constraint=risk.version==VERSION && risk.market_id==market.id @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
}

#[event]
pub struct MaintenanceRevised {
    pub schema: u8,
    pub slot: u64,
    pub domain: Address,
    pub market: u32,
    pub previous_revision: u64,
    pub revision: u64,
    pub risk_sequence: u64,
    pub previous_bps: u16,
    pub maintenance_bps: u16,
}

pub(super) fn revise_maintenance(
    ctx: &mut Context<ReviseMaintenance>,
    revision: u64,
    bps: u16,
) -> Result<()> {
    let a = &mut ctx.accounts;
    let m = &mut a.market;
    let state = &mut a.market_state;
    let risk = &mut a.risk;
    require!(
        state.revision == revision
            && risk.config_revision == revision
            && risk.initial_bps == m.initial_bps
            && risk.maintenance_bps == m.maintenance_bps
            && risk.sequence > 0
            && risk.settlement_status == 0
            && bps != m.maintenance_bps
            && bps < 10_000
            && bps <= m.initial_bps,
        Fault::Market
    );
    let previous_bps = m.maintenance_bps;
    m.maintenance_bps = bps;
    risk.maintenance_bps = bps;
    advance(&mut state.revision)?;
    risk.config_revision = state.revision;
    advance(&mut risk.sequence)?;
    emit!(MaintenanceRevised {
        schema: VERSION,
        slot: Clock::get()?.slot,
        domain: *a.domain.address(),
        market: m.id,
        previous_revision: revision,
        revision: state.revision,
        risk_sequence: risk.sequence,
        previous_bps,
        maintenance_bps: bps,
    });
    Ok(())
}

#[derive(Accounts)]
pub struct InitializeSigningDomain {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(init,payer=governance,space=8+OrderSigningDomain::INIT_SPACE,seeds=[b"sign",domain.address().as_ref()],bump)]
    pub signing: BorshAccount<OrderSigningDomain>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct InitializeRisk {
    #[account(mut)]
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(init,payer=governance,space=8+MarketRiskEntry::INIT_SPACE,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump)]
    pub risk: BorshAccount<MarketRiskEntry>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct RefreshRisk {
    #[account(seeds=[b"domain",&domain.id.to_le_bytes()],bump=domain.bump,constraint=domain.version==VERSION @ Fault::Version)]
    pub domain: BorshAccount<Domain>,
    #[account(seeds=[b"market",&market.id.to_le_bytes()],bump=market.bump,has_one=domain,constraint=market.version==VERSION @ Fault::Version)]
    pub market: BorshAccount<Market>,
    #[account(seeds=[b"mstate",&market.id.to_le_bytes()],bump=market_state.bump,has_one=market,constraint=market_state.version==VERSION @ Fault::Version)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&domain.id.to_le_bytes(),&market.id.to_le_bytes()],bump=risk.bump,has_one=domain,has_one=market,
        constraint=risk.version==VERSION && risk.profile==1 && risk.market_id==market.id @ Fault::Version)]
    pub risk: BorshAccount<MarketRiskEntry>,
    /// CHECK: exact governance-configured source, owner, PDA, layout and runtime publication clocks.
    #[account(address=market.risk_feed @ Fault::OracleBinding)]
    pub feed: UncheckedAccount,
}

pub(super) fn initialize(ctx: &mut Context<InitializeRisk>, confidence_bps: u16) -> Result<()> {
    let a = &mut ctx.accounts;
    require!(
        a.market_state.status == 0
            && a.market.risk_feed != Address::default()
            && confidence_bps < 10_000,
        Fault::Market
    );
    let now = Clock::get()?.unix_timestamp;
    require!(now >= 0, Fault::StaleOracle);
    let r = &mut a.risk;
    r.version = VERSION;
    r.bump = ctx.bumps.risk;
    r.profile = 1;
    r.domain = *a.domain.address();
    r.market = *a.market.address();
    r.market_id = a.market.id;
    r.confidence_bps = confidence_bps;
    r.config_revision = a.market_state.revision;
    r.risk_policy_version = 1;
    r.next_funding_time = now
        .checked_sub(now % 3600)
        .and_then(|start| start.checked_add(3600))
        .ok_or(Fault::Arithmetic)?;
    Ok(())
}

fn accept(
    r: &mut MarketRiskEntry,
    market: &Market,
    revision: u64,
    source: Address,
    f: &LocalMark,
    now: Publication,
) -> Result<()> {
    require!(
        f.sequence > 0
            && f.market == market.id
            && f.version == 1
            && (1..=rivalt_v03_core::MAX_ORACLE_PRICE).contains(&f.price),
        Fault::OracleBinding
    );
    require!(
        f.confidence
            .checked_mul(10_000)
            .is_some_and(|x| x <= (f.price as u128) * u128::from(r.confidence_bps)),
        Fault::OracleConfidence
    );
    require!(
        Publication {
            slot: f.slot,
            time: f.time
        }
        .within(now, LOCAL_DEV_RELAXED.oracle)
            && f.slot >= r.publish_slot
            && f.time >= r.publish_time,
        Fault::StaleOracle
    );
    let permitted_sequence = if r.source_sequence == 0 {
        true
    } else if r.source == source {
        f.sequence > r.source_sequence
    } else {
        revision > r.config_revision
    };
    require!(permitted_sequence, Fault::StaleOracle);
    advance(&mut r.sequence)?;
    r.source = source;
    r.source_sequence = f.sequence;
    r.publish_slot = f.slot;
    r.publish_time = f.time;
    r.price = f.price;
    r.confidence = f.confidence;
    r.initial_bps = market.initial_bps;
    r.maintenance_bps = market.maintenance_bps;
    r.config_revision = revision;
    Ok(())
}

pub(super) fn refresh(ctx: &mut Context<RefreshRisk>) -> Result<()> {
    let a = &mut ctx.accounts;
    refresh_mark(
        &mut a.risk,
        &a.market,
        a.market_state.revision,
        a.feed.account(),
        orders::now()?,
    )
}
pub(super) fn refresh_mark(
    risk: &mut MarketRiskEntry,
    market: &Market,
    revision: u64,
    feed: &AccountView,
    now: Publication,
) -> Result<()> {
    require!(
        *feed.owner() == TEST_ORACLE && !feed.executable() && !feed.is_writable(),
        Fault::OracleBinding
    );
    let bytes = feed.try_borrow()?;
    require!(
        bytes.len() == 8 + LocalMark::INIT_SPACE,
        Fault::OracleBinding
    );
    let f = LocalMark::try_deserialize(&mut &bytes[..]).map_err(|_| Fault::OracleBinding)?;
    let (canonical, bump) = find_program_address(
        &[b"mark", f.authority.as_ref(), &market.id.to_le_bytes()],
        &TEST_ORACLE,
    );
    require!(
        canonical == *feed.address() && bump == f.bump,
        Fault::OracleBinding
    );
    accept(risk, market, revision, canonical, &f, now)?;
    emit!(RiskSnapshotUpdated {
        schema: VERSION,
        domain: risk.domain,
        market: market.id,
        source: canonical,
        source_sequence: f.sequence,
        publish_slot: f.slot,
        publish_time: f.time,
        slot: now.slot,
        price: f.price,
        confidence: f.confidence,
        config_revision: revision,
        sequence: risk.sequence,
        risk_policy_version: risk.risk_policy_version
    });
    Ok(())
}

#[event]
pub struct RiskSnapshotUpdated {
    pub schema: u8,
    pub domain: Address,
    pub market: u32,
    pub source: Address,
    pub source_sequence: u64,
    pub publish_slot: u64,
    pub publish_time: i64,
    pub slot: u64,
    pub price: i128,
    pub confidence: u128,
    pub config_revision: u64,
    pub sequence: u64,
    pub risk_policy_version: u64,
}

#[cfg(test)]
mod tests {
    use super::*;
    fn market() -> Market {
        Market {
            version: VERSION,
            bump: 1,
            domain: Address::default(),
            id: 7,
            cross_eligible: 1,
            risk_feed: Address::new_from_array([8; 32]),
            initial_bps: 1000,
            maintenance_bps: 500,
        }
    }
    fn entry() -> MarketRiskEntry {
        MarketRiskEntry {
            version: VERSION,
            bump: 1,
            profile: 1,
            domain: Address::default(),
            market: Address::default(),
            market_id: 7,
            source: Address::default(),
            source_sequence: 0,
            publish_slot: 0,
            publish_time: 0,
            price: 0,
            confidence: 0,
            confidence_bps: 100,
            config_revision: 1,
            initial_bps: 0,
            maintenance_bps: 0,
            funding_index: 321,
            funding_epoch: 8,
            next_funding_time: 10_000,
            #[cfg(feature = "local-cross-sessions")]
            cross_holds: 0,
            #[cfg(feature = "local-cross-sessions")]
            isolated_default: false,
            settlement_status: 0,
            risk_policy_version: 4,
            default_epoch: 2,
            sequence: 0,
        }
    }
    #[cfg(feature = "local-cross-sessions")]
    #[test]
    fn release_only_the_last_cross_case_and_keep_isolated_evidence() {
        let mut r = entry();
        r.change_cross_hold(true).unwrap();
        assert_eq!(
            (
                r.cross_holds,
                r.settlement_status,
                r.default_epoch,
                r.risk_policy_version
            ),
            (1, 1, 3, 5)
        );
        r.change_cross_hold(true).unwrap();
        r.change_cross_hold(false).unwrap();
        assert_eq!(
            (
                r.cross_holds,
                r.settlement_status,
                r.default_epoch,
                r.risk_policy_version
            ),
            (1, 1, 3, 5)
        );
        r.change_cross_hold(false).unwrap();
        assert_eq!(
            (
                r.cross_holds,
                r.settlement_status,
                r.default_epoch,
                r.risk_policy_version
            ),
            (0, 0, 3, 6)
        );
        assert!(r.change_cross_hold(false).is_err());
        r.change_cross_hold(true).unwrap();
        r.mark_isolated_default();
        r.change_cross_hold(false).unwrap();
        assert_eq!(
            (
                r.cross_holds,
                r.settlement_status,
                r.default_epoch,
                r.risk_policy_version
            ),
            (0, 1, 4, 7)
        );
        assert!(r.has_isolated_default());
    }

    fn mark() -> LocalMark {
        LocalMark {
            version: 1,
            bump: 1,
            authority: Address::default(),
            market: 7,
            sequence: 1,
            price: 100,
            confidence: 1,
            slot: 50,
            time: 100,
        }
    }
    #[test]
    fn check_both_publication_clocks_and_due_funding_independently() {
        let mut r = entry();
        let m = market();
        let f = mark();
        let boundary = Publication {
            slot: 4050,
            time: 700,
        };
        assert!(r.ordinary_snapshot(boundary, 1).is_err());
        accept(&mut r, &m, 1, m.risk_feed, &f, boundary).unwrap();
        let snapshot = r.ordinary_snapshot(boundary, 1).unwrap();
        assert_eq!(snapshot.index, 321);
        assert_eq!(snapshot.price, f.price * rivalt_v03_core::PRICE_QUANTUM);
        for now in [
            Publication {
                slot: 4051,
                ..boundary
            },
            Publication {
                time: 701,
                ..boundary
            },
            Publication {
                slot: 49,
                time: 100,
            },
            Publication { slot: 50, time: 99 },
        ] {
            assert!(r.ordinary_snapshot(now, 1).is_err());
        }
        assert!(r.ordinary_snapshot(boundary, 2).is_err());
        r.next_funding_time = 700;
        assert!(r.ordinary_snapshot(boundary, 1).is_err());
        assert!(r
            .ordinary_snapshot(
                Publication {
                    time: 699,
                    ..boundary
                },
                1
            )
            .is_ok());
    }
    #[test]
    fn first_mark_after_an_empty_epoch_still_requires_monotone_source_updates() {
        let mut r = entry();
        r.sequence = 1;
        let m = market();
        let f = mark();
        let now = Publication {
            slot: f.slot,
            time: f.time,
        };
        accept(&mut r, &m, 1, m.risk_feed, &f, now).unwrap();
        assert_eq!((r.sequence, r.source_sequence), (2, 1));
        assert!(accept(&mut r, &m, 1, m.risk_feed, &f, now).is_err());
    }

    #[test]
    fn refresh_preserves_funding_and_default_policy_even_with_a_new_source() {
        let m = market();
        let now = Publication {
            slot: 500,
            time: 600,
        };
        let mut r = entry();
        r.settlement_status = 1;
        let mut f = mark();
        accept(&mut r, &m, 1, m.risk_feed, &f, now).unwrap();
        assert!(r.ordinary_snapshot(now, 1).is_err());
        assert_eq!(
            (
                r.settlement_status,
                r.risk_policy_version,
                r.default_epoch,
                r.funding_index,
                r.funding_epoch,
                r.next_funding_time
            ),
            (1, 4, 2, 321, 8, 10_000)
        );
        assert!(accept(&mut r, &m, 1, m.risk_feed, &f, now).is_err());
        let mut replacement = market();
        replacement.risk_feed = Address::new_from_array([9; 32]);
        assert!(accept(&mut r, &replacement, 1, replacement.risk_feed, &f, now).is_err());
        f.time -= 1;
        assert!(accept(&mut r, &replacement, 2, replacement.risk_feed, &f, now).is_err());
        f.time += 1;
        accept(&mut r, &replacement, 2, replacement.risk_feed, &f, now).unwrap();
        assert_eq!(
            (
                r.sequence,
                r.source_sequence,
                r.settlement_status,
                r.risk_policy_version
            ),
            (2, 1, 1, 4)
        );
        f.sequence += 1;
        f.confidence = u128::MAX;
        assert!(accept(&mut r, &replacement, 2, replacement.risk_feed, &f, now).is_err());
        assert_eq!((r.sequence, r.confidence), (2, 1));
    }
}
