//! Permissionless payment from funded, flat claims while other positions stay live.
use super::*;
use crate::events::BackedClosedClaimsSettled;
use crate::instructions::account_cash::listed::ListedMargin;
use default_plan_selection::market_indexed::{backed_closed::backed_closed_claims, Cell, Member};

pub(crate) const SETTLE: [u8; 8] = [186, 0, 159, 135, 34, 187, 27, 237];

struct BookFunds {
    pool: u64,
    insurance: u64,
    fees: u64,
}

fn funds(view: &AccountView, venue: &BorshAccount<Venue>, market: u16) -> Result<BookFunds> {
    if market < MARKET_COUNT as u16 {
        let ledger = MarketLedger::try_deserialize(&mut &view.try_borrow()?[..])?;
        let key = venue.markets[usize::from(market)];
        listing_key(view, &[b"ledger-v3", key.as_ref(), &[ledger.bump]])?;
        require!(
            ledger.schema_version == SCHEMA_VERSION
                && ledger.venue == *venue.address()
                && ledger.market == key
                && u16::from(ledger.market_index) == market,
            ClearingError::Resolution
        );
        let data=view.try_borrow()?;
        let tail=data.get(MarketLedger::DISCRIMINATOR.len()+MarketLedger::INIT_SPACE..).ok_or(ClearingError::Resolution)?;
        crate::market_fees::clean_tail(tail)?;
        Ok(BookFunds {
            pool: ledger.settlement,
            insurance: ledger.insurance,
            fees: ledger.fees,
        })
    } else {
        let listing = find_program_address(
            &[
                b"market-listing",
                venue.address().as_ref(),
                &market.to_le_bytes(),
            ],
            &crate::ID,
        )
        .0;
        let book = ListedMarketBook::try_deserialize(&mut &view.try_borrow()?[..])?;
        listing_key(view, &[b"listed-book", listing.as_ref(), &[book.bump]])?;
        require!(
            book.schema_version == LISTING_SCHEMA && book.listing == listing,
            ClearingError::Resolution
        );
        Ok(BookFunds {
            pool: book.settlement,
            insurance: book.insurance,
            fees: book.fees,
        })
    }
}

fn consume_pool(view: &mut AccountView, market: u16, safety: &VenueSafety) -> Result<()> {
    let mut bytes = view.try_borrow_mut()?;
    if market < MARKET_COUNT as u16 {
        let mut ledger = MarketLedger::try_deserialize(&mut &bytes[..])?;
        // The sealed listed venue advances the safety epoch at activation.
        // A live inline backing certificate requires its own contribution update.
        require!(
            ledger.backing.epoch == 0 || ledger.backing.safety_epoch != safety.epoch,
            ClearingError::Resolution
        );
        ledger.settlement = 0;
        increment(&mut ledger.version)?;
        increment(&mut ledger.liability_version)?;
        crate::wire::write_account(&ledger, &mut bytes)
    } else {
        let mut book = ListedMarketBook::try_deserialize(&mut &bytes[..])?;
        require!(book.gross_lots == 0, ClearingError::Reconciliation);
        book.settlement = 0;
        crate::wire::write_account(&book, &mut bytes)
    }
}

#[inline(never)]
fn read_root(view: &AccountView, venue: &Address, markets: &[u16]) -> Result<(u64, Member, bool)> {
    let bytes = view.try_borrow()?;
    let root = Box::new(MarginAccount::try_deserialize(&mut &bytes[..])?);
    listing_key(
        view,
        &[
            b"margin-v3",
            root.portfolio.as_ref(),
            &root.subaccount_index.to_le_bytes(),
            &[root.bump],
        ],
    )?;
    require!(
        root.schema_version == SCHEMA_VERSION
            && root.revision > 0
            && root.venue == *venue
            && root.lifecycle == MEMBER_FINANCIAL
            && root.activation_generation > 0,
        ClearingError::Resolution
    );
    let model = account_trading::model(&root)?;
    let tail = bytes
        .get(MARGIN_ALLOCATION..)
        .ok_or(ClearingError::Resolution)?;
    let directory = ListedMargin::stored_directory(&root, tail)?;
    let mut cells = vec![Cell::default(); markets.len()];
    let cell = |position: clearing_accounting::Position| -> Result<Cell> {
        // Open inventory is a dependency, irrespective of its current price.
        let claim = if position.lots == 0 {
            i64::try_from(position.virtual_scaled).map_err(|_| ClearingError::Resolution)?
        } else {
            0
        };
        Ok(Cell {
            claim,
            lots: position.lots,
            eligible: 0,
        })
    };
    for (i, position) in model.positions.iter().enumerate() {
        cells[i] = cell(*position)?;
    }
    for (binding, image) in directory.records() {
        let i = markets
            .binary_search(&binding.market)
            .map_err(|_| ClearingError::Resolution)?;
        cells[i] = cell(image.position)?;
    }
    let reserved = root.reserved != 0 || root.book.orders.iter().any(|entry| entry.order.active());
    Ok((
        root.id,
        Member {
            cash: u32::try_from(root.cash).map_err(|_| ClearingError::Resolution)?,
            cells,
        },
        reserved,
    ))
}

fn pay_root(view: &mut AccountView, cash: u64) -> Result<()> {
    let mut bytes = view.try_borrow_mut()?;
    let mut root = Box::new(MarginAccount::try_deserialize(&mut &bytes[..])?);
    let directory = ListedMargin::stored_directory(&root, &bytes[MARGIN_ALLOCATION..])?;
    if !directory.records().is_empty() {
        let cleared: Vec<_> = directory
            .records()
            .iter()
            .map(|(_, image)| {
                let mut next = *image;
                next.position.virtual_scaled = 0;
                next
            })
            .collect();
        checked(
            checked(directory.successor(&cleared, &[]))?
                .write_listed_bytes(&mut bytes[MARGIN_ALLOCATION..]),
        )?;
    }
    for position in &mut root.positions {
        position.virtual_scaled = 0;
    }
    root.cash = cash;
    crate::instructions::account_cash::advance(&mut root)?;
    crate::wire::write_account(&*root, &mut bytes[..MARGIN_PREFIX])
}

pub(crate) fn settle(
    ctx: &mut Context<SettleBackedClosedClaims>,
    events: &mut crate::event_cpi::Payloads,
    safety_epoch: u64,
    target_id: u64,
) -> Result<()> {
    let mut remaining = ctx.remaining_accounts()?;
    let a = &mut ctx.accounts;
    listed_venue::identity(&a.venue, &a.safety)?;
    require!(
        a.safety.epoch == safety_epoch && a.directory.schema_version == LISTING_SCHEMA,
        ClearingError::Resolution
    );
    registry_hash(&a.registry)?;
    let count = usize::from(a.directory.count);
    let members =
        usize::try_from(a.registry.financial_count).map_err(|_| ClearingError::Resolution)?;
    require!(
        count > 0
            && count <= a.directory.markets.len()
            && (1..=member_capacity(count)).contains(&members)
            && remaining.len() == count + MARKET_COUNT + members,
        ClearingError::Resolution
    );
    let mut markets = vec![0, 1];
    markets.extend_from_slice(&a.directory.markets[..count]);
    require!(
        markets.windows(2).all(|p| p[0] < p[1])
            && a.directory.markets[count..].iter().all(|&id| id == 0),
        ClearingError::Resolution
    );
    let (books, roots) = remaining.split_at_mut(markets.len());
    let accounts = books
        .iter()
        .zip(&markets)
        .map(|(v, &m)| funds(v, &a.venue, m))
        .collect::<Result<Vec<_>>>()?;
    let mut ids = Vec::with_capacity(members);
    let mut rows = Vec::with_capacity(members);
    let mut reserved = Vec::with_capacity(members);
    for view in roots.iter() {
        let (id, row, orders) = read_root(view, a.venue.address(), &markets)?;
        require!(
            id < a.registry.next_id && ids.last().is_none_or(|prior| *prior < id),
            ClearingError::Resolution
        );
        ids.push(id);
        rows.push(row);
        reserved.push(orders);
    }
    let total: u128 = rows.iter().map(|row| u128::from(row.cash)).sum::<u128>()
        + accounts
            .iter()
            .map(|book| u128::from(book.pool) + u128::from(book.insurance) + u128::from(book.fees))
            .sum::<u128>();
    account_custody::vault_backed(&a.custody, a.vault.amount())?;
    require!(
        total == u128::from(a.custody.allocated_vault),
        ClearingError::Reconciliation
    );
    let target = ids
        .binary_search(&target_id)
        .map_err(|_| ClearingError::Resolution)?;
    let pools = accounts.iter().map(|b| b.pool).collect::<Vec<_>>();
    let result = backed_closed_claims(&rows, &pools, target, &reserved)
        .map_err(|_| ClearingError::Resolution)?;
    let mut affected = Vec::new();
    let mut paid_ids = Vec::new();
    let mut paid_cash = Vec::new();
    let mut paid_pool = 0u128;
    for (i, (view, &market)) in books.iter_mut().zip(&markets).enumerate() {
        let selected = result.markets & (1 << i) != 0;
        require!(!selected || view.is_writable(), ClearingError::Resolution);
        if selected {
            consume_pool(view, market, &a.safety)?;
            affected.push(market);
            paid_pool += u128::from(pools[i]);
        }
    }
    let (mut before, mut after) = (0u128, 0u128);
    for (i, (view, paid)) in roots.iter_mut().zip(result.cash).enumerate() {
        require!(
            view.is_writable() == paid.is_some(),
            ClearingError::Resolution
        );
        if let Some(cash) = paid {
            before += u128::from(rows[i].cash);
            after += u128::from(cash);
            paid_ids.push(ids[i]);
            paid_cash.push(cash);
            pay_root(view, cash)?;
        }
    }
    require!(after == before + paid_pool, ClearingError::Reconciliation);
    events.emit(
        &BackedClosedClaimsSettled {
            venue: *a.venue.address(),
            slot: Clock::get()?.slot,
            target_id,
            markets: affected,
            member_ids: paid_ids,
            final_cash: paid_cash,
        },
        a.event_authority.account().clone(),
    )
}
