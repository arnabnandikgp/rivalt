//! A funded cash movement never opens a slot. Its donor must cover all current
//! obligations and the adverse funding endpoint on every occupied market.
use super::*;
use clearing_accounting::market_slots::storage::HEADER_BYTES;
use financial_core::{cash_add, cash_sub};

impl ListedMargin {
    pub(crate) fn load_cash(
        root: &mut BorshAccount<MarginAccount>,
        base: &Snapshot,
        donor: bool,
    ) -> Result<Self> {
        require!(root.lifecycle == MEMBER_FINANCIAL, ClearingError::Profile);
        let bytes = Self::read_directory(root)?;
        let directory = Self::stored_directory(root, &bytes)?;
        Ok(Self {
            root: base.refresh(root, donor)?,
            directory,
        })
    }

    /// Decode an existing root without letting the caller choose an isolated maker's market.
    pub(crate) fn stored_directory(root: &MarginAccount, bytes: &[u8]) -> Result<MarketSlots> {
        require!(
            bytes.len()
                == initial_margin_size(root.mode, root.isolated_market_index) - MARGIN_ALLOCATION,
            ClearingError::Profile
        );
        if bytes.is_empty() {
            return Ok(MarketSlots::new(Mode::CashOnly, 0));
        }
        let mode = if root.mode == MODE_CROSS {
            Mode::Cross
        } else {
            require!(
                root.mode == MODE_ISOLATED
                    && root.isolated_market_index == LISTED_CAPITAL_TAG
                    && root.role == ROLE_MAKER,
                ClearingError::Profile
            );
            // A listed maker has space for exactly one record. The directory
            // decoder checks its binding, count, entry cost and unused bytes.
            let id = u16::from_le_bytes(bytes[HEADER_BYTES..HEADER_BYTES + 2].try_into().unwrap());
            if id == 0 {
                Mode::CashOnly
            } else {
                Mode::Isolated(usize::from(id))
            }
        };
        checked(MarketSlots::from_listed_bytes(bytes, mode, &[]))
    }

    pub(crate) fn needs_source(&self, market: u16) -> bool {
        self.directory
            .records()
            .iter()
            .any(|(_, image)| image.market == market && image.position.lots != 0)
    }

    pub(crate) fn change_cash(
        &mut self,
        base: &Snapshot,
        sources: &[MarketWindow],
        amount: u64,
        donor: bool,
    ) -> Result<()> {
        require!(amount > 0, ClearingError::Amount);
        let mut model = trading::model(&self.root)?;
        model.cash = checked(if donor {
            cash_sub(model.cash, amount)
        } else {
            cash_add(model.cash, amount)
        })?;
        self.accrue_portfolio(base, sources, &model, donor)?;
        super::super::advance(&mut self.root)?;
        self.root.cash = model.cash;
        Ok(())
    }

    pub(super) fn accrue_portfolio(
        &mut self,
        base: &Snapshot,
        sources: &[MarketWindow],
        model: &financial_core::margin::Margin,
        require_margin: bool,
    ) -> Result<()> {
        let (mut slots, mut windows) = base.base_risk_inputs(model)?;
        let mut images = Vec::with_capacity(self.directory.records().len());
        for (_, stored) in self.directory.records() {
            let mut image = *stored;
            if image.position.lots != 0 {
                let index = sources
                    .binary_search_by_key(&image.market, |source| source.market)
                    .map_err(|_| ClearingError::OracleSource)?;
                let window = sources[index];
                image.position = position_of(checked(
                    participant_of(&self.root, image.position).accrued(window.current.funding),
                )?);
                windows.push(window);
            }
            slots.push(OccupiedSlot {
                market: image.market,
                position: image.position,
            });
            images.push(image);
        }
        if require_margin {
            check_available_cash(model, &slots, &windows)?;
        }
        let directory = checked(self.directory.successor(&images, &[]))?;
        self.directory = directory;
        Ok(())
    }
}

use crate::events::{ListedCashAccrued, ListedCashCheckpoint, ListedCashPositions};
use anchor_lang::AccountDeserialize;

pub(crate) struct CashSources {
    pub windows: Vec<MarketWindow>,
    checkpoints: Vec<ListedCashCheckpoint>,
}

impl CashSources {
    pub(crate) fn read(
        venue: &BorshAccount<Venue>,
        views: &mut [AccountView],
        donor: &ListedMargin,
        recipient: Option<&ListedMargin>,
        clock: &Clock,
    ) -> Result<Self> {
        Self::for_portfolio(venue, views, donor, recipient, false, clock)
    }

    fn for_portfolio(
        venue: &BorshAccount<Venue>,
        views: &mut [AccountView],
        donor: &ListedMargin,
        recipient: Option<&ListedMargin>,
        increases_risk: bool,
        clock: &Clock,
    ) -> Result<Self> {
        let mut ids: Vec<u16> = donor
            .directory
            .records()
            .iter()
            .chain(
                recipient
                    .into_iter()
                    .flat_map(|margin| margin.directory.records()),
            )
            .filter(|(_, image)| image.position.lots != 0)
            .map(|(key, _)| key.market)
            .collect();
        ids.sort_unstable();
        ids.dedup();
        require!(views.len() == ids.len() * 2, ClearingError::OracleSource);
        let mut result = Self {
            windows: Vec::with_capacity(ids.len()),
            checkpoints: Vec::with_capacity(ids.len()),
        };
        for (id, pair) in ids.into_iter().zip(views.chunks_exact_mut(2)) {
            let action = donor.needs_source(id).then_some(increases_risk);
            let (window, checkpoint) = load_window(venue, id, pair, action, clock, true)?;
            result.windows.push(window);
            result.checkpoints.push(checkpoint);
        }
        Ok(result)
    }

    pub(crate) fn emit(
        self,
        venue: Address,
        slot: u64,
        roots: &[(&BorshAccount<MarginAccount>, &ListedMargin)],
        events: &mut crate::event_cpi::Payloads,
        authority: AccountView,
    ) -> Result<()> {
        let mut positions = Vec::new();
        for &(account, margin) in roots {
            if !margin.directory.records().is_empty() {
                positions.push(ListedCashPositions {
                    margin: *account.address(),
                    positions: margin.packed_positions(account.account().data_len())?,
                });
            }
        }
        events.emit(
            &ListedCashAccrued {
                venue,
                slot,
                roots: positions,
                checkpoints: self.checkpoints,
            },
            authority,
        )
    }

    /// Select the route against the current funding window. Journal capture
    /// precedes writing any of the resulting checkpoints.
    #[cfg(feature = "listed-venue-default")]
    pub(crate) fn for_listed_order(
        venue: &BorshAccount<Venue>, trader: &ListedMargin, selected: u16,
        views: &mut [AccountView], increase: bool, clock: &Clock,
    ) -> Result<Self> {
        let ids = trader.directory.records().iter()
            .filter(|(binding, image)| binding.market != selected && image.position.lots != 0)
            .map(|(binding, _)| binding.market);
        require!(views.len()%2==0, ClearingError::OracleSource);
        let mut pairs = views.chunks_exact_mut(2);
        let mut result = Self { windows: Vec::new(), checkpoints: Vec::new() };
        for id in ids {
            let pair = pairs.next().ok_or(ClearingError::OracleSource)?;
            let (window, checkpoint) = load_window(venue, id, pair, Some(increase), clock, false)?;
            result.windows.push(window);
            result.checkpoints.push(checkpoint);
        }
        require!(pairs.next().is_none(), ClearingError::OracleSource);
        Ok(result)
    }

    #[cfg(feature = "listed-venue-default")]
    pub(crate) fn commit_route(
        self, views: &mut [AccountView], venue: Address, trader: Address, market: u16, slot: u64,
        events: &mut crate::event_cpi::Payloads, authority: AccountView,
    ) -> Result<()> {
        if self.checkpoints.is_empty() { return Ok(()); }
        require!(views.len()==self.checkpoints.len()*2, ClearingError::OracleSource);
        for (pair, checkpoint) in views.chunks_exact_mut(2).zip(&self.checkpoints) {
            require!(pair[1].address()==&checkpoint.funding, ClearingError::OracleSource);
            let mut funding=ListedFunding::try_deserialize(&mut &pair[1].try_borrow()?[..])?;
            funding.values.funding_index_scaled=checkpoint.funding_index_scaled;
            funding.values.funding_time=checkpoint.funding_time;
            crate::wire::write_account(&funding,&mut pair[1].try_borrow_mut()?[..])?;
        }
        events.emit(&crate::events::ListedRouteFundingAccrued {
            venue, trader, market, slot, checkpoints:self.checkpoints,
        },authority)
    }
}

#[inline(never)]
fn load_window(
    venue: &BorshAccount<Venue>,
    id: u16,
    pair: &mut [AccountView],
    risk_increase: Option<bool>,
    clock: &Clock,
    persist: bool,
) -> Result<(MarketWindow, ListedCashCheckpoint)> {
    let listing = MarketListing::try_deserialize(&mut &pair[0].try_borrow()?[..])?;
    let mut funding = ListedFunding::try_deserialize(&mut &pair[1].try_borrow()?[..])?;
    let key = *pair[0].address();
    let funding_key = *pair[1].address();
    require!(
        listing.schema_version == LISTING_SCHEMA
            && listing.status == LISTING_QUALIFICATION
            && listing.market_id == id
            && listing.venue == *venue.address()
            && listing.quote_mint == venue.quote_mint
            && funding.schema_version == LISTING_SCHEMA
            && funding.listing == key,
        ClearingError::OracleSource
    );
    let listing_pda = create_program_address(
        &[
            b"market-listing",
            venue.address().as_ref(),
            &id.to_le_bytes(),
            &[listing.bump],
        ],
        &crate::ID,
    )
    .map_err(|_| ClearingError::OracleSource)?;
    let funding_pda = create_program_address(
        &[b"listed-funding", key.as_ref(), &[funding.bump]],
        &crate::ID,
    )
    .map_err(|_| ClearingError::OracleSource)?;
    require!(
        key == listing_pda && funding_key == funding_pda,
        ClearingError::OracleSource
    );
    let mut market = funding.values.market(&listing);
    if let Some(increase) = risk_increase {
        crate::engine::oracle::action(&market, clock, increase)?;
    }
    crate::engine::oracle::materialize(2, &mut market, clock)?;
    let [funding_low, funding_high] = crate::engine::oracle::funding_bounds(2, &market, clock)?;
    let index = market.funding_index_scaled;
    funding.values.funding_index_scaled = index;
    funding.values.funding_time = market.funding_time;
    if persist {
        crate::wire::write_account(&funding, &mut pair[1].try_borrow_mut()?[..])?;
    }
    Ok((
        MarketWindow {
            market: id,
            current: financial_core::margin::Risk {
                lower: market.lower,
                upper: market.upper,
                funding: index,
            },
            funding_low,
            funding_high,
        },
        ListedCashCheckpoint {
            market: id,
            funding: funding_key,
            funding_index_scaled: index,
            funding_time: market.funding_time,
        },
    ))
}

/// The inline fill has already charged its fee, accrued both inline markets
/// and advanced the root. Check those exact results together with every listed
/// liability before the transaction can commit. Emit only the directory delta.
#[cfg(feature = "listed-venue-default")]
#[inline(never)]
pub(crate) fn admit_inline_fill(
    identity: &mut crate::instructions::AccountRouteIdentity,
    views: &mut [AccountView],
    risk_increase: bool,
    events: &mut crate::event_cpi::Payloads,
    authority: AccountView,
) -> Result<()> {
    let bytes = ListedMargin::read_directory(&mut identity.trader)?;
    let directory = ListedMargin::stored_directory(&identity.trader, &bytes)?;
    if directory.records().is_empty() {
        require!(views.is_empty(), ClearingError::OracleSource);
        return Ok(());
    }
    let clock = Clock::get()?;
    let selected = usize::from(identity.market.index);
    let mut markets = [None; 2];
    markets[selected] = Some(&**identity.market);
    markets[1-selected] = identity.other_market.as_deref().map(|market| &**market);
    let base = Snapshot::optional(markets, &clock)?;
    let mut trader = ListedMargin { root: trading::root_view(&identity.trader)?, directory };
    let funding = CashSources::for_portfolio(&identity.venue, views, &trader, None, risk_increase, &clock)?;
    let model = trading::model(&trader.root)?;
    trader.accrue_portfolio(&base, &funding.windows, &model, true)?;
    trader.commit_directory(&mut identity.trader)?;
    funding.emit(*identity.venue.address(), clock.slot, &[(&identity.trader, &trader)], events, authority)
}

#[inline(never)]
pub(crate) fn apply(
    identity: &super::super::AccountFinancialIdentity,
    donor: &mut BorshAccount<MarginAccount>,
    recipient: Option<&mut BorshAccount<MarginAccount>>,
    sources: &mut [AccountView],
    amount: u64,
    events: &mut crate::event_cpi::Payloads,
    authority: AccountView,
) -> Result<Clock> {
    crate::instructions::maker_liquidity::routes::listed_venue::identity(
        &identity.venue,
        &identity.safety,
    )?;
    let base = Snapshot::optional(identity.markets(), &Clock::get()?)?;
    let mut debit = ListedMargin::load_cash(donor, &base, true)?;
    let mut recipient = recipient;
    let credit = recipient
        .as_deref_mut()
        .map(|root| ListedMargin::load_cash(root, &base, false))
        .transpose()?;
    let funding = CashSources::read(
        &identity.venue,
        sources,
        &debit,
        credit.as_ref(),
        &base.clock,
    )?;
    debit.change_cash(&base, &funding.windows, amount, true)?;
    let venue = *identity.venue.address();
    if let (Some(recipient), Some(mut credit)) = (recipient, credit) {
        credit.change_cash(&base, &funding.windows, amount, false)?;
        debit.commit(donor)?;
        credit.commit(recipient)?;
        funding.emit(
            venue,
            base.clock.slot,
            &[(donor, &debit), (recipient, &credit)],
            events,
            authority,
        )?;
    } else {
        debit.commit(donor)?;
        funding.emit(
            venue,
            base.clock.slot,
            &[(donor, &debit)],
            events,
            authority,
        )?;
    }
    Ok(base.clock)
}
