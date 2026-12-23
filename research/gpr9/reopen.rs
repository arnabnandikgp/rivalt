// Research bank only. A successful draw never changes the payout gate here.
// Reopening is a separate, current, complete check over this bounded universe.
#[derive(Accounts)]
pub struct ReconcileWave {
    pub funds: Nested<ReceiptResources>,
    #[account(seeds=[b"mstate",&funds.market.id.to_le_bytes()],bump=market_state.bump,constraint=market_state.market==*funds.market.address(),constraint=market_state.version==VERSION && matches!(market_state.status,2|3) @ Fault::Market)]
    pub market_state: BorshAccount<MarketState>,
    #[account(mut,seeds=[b"risk_snap",&funds.domain.id.to_le_bytes(),&funds.market.id.to_le_bytes()],bump=risk.bump,constraint=risk.domain==*funds.domain.address(),constraint=risk.market==*funds.market.address(),constraint=risk.version==VERSION && risk.market_id==funds.market.id @ Fault::Version)]
    pub risk: Box<BorshAccount<MarketRiskEntry>>,
    #[account(seeds=[b"risk_layout",&funds.market.id.to_le_bytes()],bump=layout.bump,constraint=layout.domain==*funds.domain.address(),constraint=layout.version==VERSION && layout.market==funds.market.id @ Fault::RiskLayout)]
    pub layout: BorshAccount<RiskLayout>,
    #[account(seeds=[b"default_case",funds.domain.address().as_ref(),&funds.market.id.to_le_bytes(),&2u64.to_le_bytes()],bump=evidence.bump)]
    pub evidence: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"default_case",funds.domain.address().as_ref(),&funds.market.id.to_le_bytes(),&1u64.to_le_bytes()],bump=prior.bump)]
    pub prior: Box<BorshAccount<DefaultCase>>,
    #[account(seeds=[b"margin",wallet.owner.as_ref(),&wallet.id.to_le_bytes()],bump=wallet.bump,constraint=wallet.version==VERSION && wallet.domain==*funds.domain.address() && wallet.kind==0 && wallet.mode==1 && wallet.closed==0 && wallet.home_shard==0 @ Fault::Mode)]
    pub wallet: Box<BorshAccount<Margin>>,
}

#[event]
pub struct WaveReconciled {
    pub market: u32,
    pub epoch: u64,
    pub old_revision: u64,
    pub new_revision: u64,
    pub current_price: i128,
    pub current_index: i128,
    pub remaining_sources: i64,
    pub protected: i128,
    pub ordinary: i128,
}

// A census of current nonempty financial sources, not a count of receipts.
// One slot in each market counts the complete wallet once in that market.
#[inline(never)]
fn census(a: &mut Accounts, market: Address, offset: i64) -> Result<i64> {
    let mut n = offset;
    for i in 0..FEE_COUNTER_COUNT {
        let r = a.witness(
            key(&[b"fee_counter", market.as_ref(), &[i]]),
            Fault::Backing,
        )?;
        let stripe: FeeCounter = a.read(r)?;
        require!(
            stripe.version == VERSION && stripe.shard == i && stripe.market == market,
            Fault::Backing
        );
        n = n
            .checked_add(stripe.review_delta)
            .ok_or(Fault::Arithmetic)?;
    }
    Ok(n)
}

#[inline(never)]
fn wallet_mark(a: &mut Accounts, c: &ReconcileWave, snap: Snapshot) -> Result<(i128, i128)> {
    let w = &c.wallet;
    require!(
        w.slots.len() == 2 && w.reserved == 0 && w.active_session() == 0,
        Fault::IncompletePortfolio
    );
    let mut rows = Vec::new();
    let now = orders::now()?;
    let mut target = None;
    for slot in &w.slots {
        require!(
            !slot.has_orders() && slot.reservations == 0,
            Fault::Obligation
        );
        let p = slot.financial()?;
        let m = if slot.market == c.funds.market.id {
            require!(target.is_none() && p.q != 0, Fault::IncompletePortfolio);
            target = Some(p);
            snap
        } else {
            a.snapshot(
                c.funds.domain.id,
                *c.funds.domain.address(),
                slot.market,
                now,
            )?
        };
        rows.push((slot.market, p, m));
    }
    let health = rivalt_v03_core::risk::portfolio_funded(i128::from(w.cash) * SCALE, 0, &rows)
        .map_err(|_| Fault::IncompletePortfolio)?;
    require!(health.equity >= 0, Fault::CrossDefaultRequired);
    let p = target.ok_or(Fault::IncompletePortfolio)?;
    let t = rivalt_v03_core::risk::portfolio(0, 0, &[(c.funds.market.id, p, snap)])
        .map_err(|_| Fault::Arithmetic)?
        .equity;
    Ok((p.q, t))
}

#[inline(never)]
fn surviving_cells(
    a: &mut Accounts,
    c: &ReconcileWave,
    snap: Snapshot,
) -> Result<(i64, i128, i128)> {
    let x = snap
        .price
        .checked_sub(snap.index)
        .ok_or(Fault::Arithmetic)?;
    let width = i128::from(c.layout.tick_width) * rivalt_v03_core::PRICE_QUANTUM;
    let (mut count, mut q, mut t) = (0i64, 0i128, 0i128);
    // Only page zero, exactly two shards, a known receiver band and two
    // opposing bands. Anything outside this cover must fail the census.
    for side in 0..=1 {
        for shard in 0..2 {
            let mut loc = Location {
                side,
                page: 0,
                offset: 0,
            };
            let k = a.witness(
                loc.address(c.funds.market.id, shard).0,
                Fault::MissingPreparedPage,
            )?;
            for offset in if side == 0 { 0..=3 } else { 5..=7 } {
                loc.offset = offset;
                let (_, cell) = ticks::read_cell(&a.views[k], &c.layout, shard, loc)?;
                if side == 0 && offset == 3 {
                    require!(
                        cell.generation == 3 && cell.members == 0,
                        Fault::StaleMembership
                    );
                }
                if cell.members == 0 {
                    continue;
                }
                let y = cell.q.checked_mul(x).ok_or(Fault::Arithmetic)?;
                let equity = y.checked_sub(cell.w).ok_or(Fault::Arithmetic)?;
                let lo = width * i128::from(offset);
                let solvent = if cell.members == 1 {
                    equity >= 0
                } else if side == 0 {
                    x >= lo + width
                } else {
                    x <= lo
                };
                require!(
                    solvent && (if side == 0 { cell.q > 0 } else { cell.q < 0 }),
                    Fault::DefaultRestricted
                );
                count = count
                    .checked_add(i64::from(cell.members))
                    .ok_or(Fault::Arithmetic)?;
                q = q.checked_add(cell.q).ok_or(Fault::Arithmetic)?;
                let cash = i128::try_from(cell.cash).map_err(|_| Fault::Arithmetic)?;
                t = t
                    .checked_add(equity.checked_sub(cash).ok_or(Fault::Arithmetic)?)
                    .ok_or(Fault::Arithmetic)?;
            }
        }
    }
    Ok((count, q, t))
}

#[inline(never)]
pub(crate) fn reconcile(
    ctx: &mut Context<ReconcileWave>,
    revision: u64,
    sequence: u64,
) -> Result<()> {
    let mut accounts = Accounts::new(ctx.remaining_accounts()?)?;
    let a = &mut ctx.accounts;
    let f = &a.funds;
    let market = f.market.id;
    let domain = *f.domain.address();
    let e = &a.evidence;
    let g = &a.prior;
    require!(
        recovery::enabled(market)
            && a.layout.shards == 2
            && a.layout.tick_width == 20_500_000
            && a.risk.default_epoch == 2
            && a.risk.settlement_status == 1
            && a.risk.cross_holds == 0
            && a.risk.has_isolated_default()
            && a.risk.risk_policy_version == revision
            && e.version == VERSION
            && e.epoch == 2
            && e.policy_revision == revision
            && e.domain == domain
            && e.market == market
            && g.version == VERSION
            && g.epoch == 1
            && g.domain == domain
            && g.market == market
            && g.budget > 0,
        Fault::DefaultEpoch
    );
    require!(a.risk.sequence == sequence, Fault::StaleMembership);
    require!(
        e.progress_step == 3
            && e.finished_lots
                == e.group_lots
                    .checked_add(i128::from(e.q))
                    .ok_or(Fault::Arithmetic)?
            && e.finished_members == u64::from(e.group_members) + 1,
        Fault::DefaultRestricted
    );
    let snap = a
        .risk
        .current_snapshot(orders::now()?, a.market_state.revision)?;
    let expected = census(
        &mut accounts,
        *f.market.address(),
        f.settlement.review_offset,
    )?;
    let (wallet_q, wallet_t) = wallet_mark(&mut accounts, a, snap)?;
    let (members, q, t) = surviving_cells(&mut accounts, a, snap)?;
    accounts.finish()?;
    require!(
        expected == members + 1 && q.checked_add(wallet_q) == Some(0),
        Fault::IncompletePortfolio
    );
    // Negative-only cohort closures carry no residual claim or refundable
    // fraction here. The actual collected + insured amount is already reserved.
    let protected = g.budget.checked_sub(g.redeemed).ok_or(Fault::Backing)?;
    let ordinary = i128::try_from(f.settlement.pool_subatoms).map_err(|_| Fault::Backing)?;
    let resources = ordinary.checked_add(protected).ok_or(Fault::Arithmetic)?;
    require!(
        protected >= g.remaining
            && g.remaining >= 0
            && ordinary == e.resources
            && f.settlement.dust_subatoms == 0
            && f.journal.refund_units == 0
            && f.journal.gross_drawn <= f.journal.limit_atoms
            && f.insurance_vault.amount() >= f.insurance.funded
            && t.checked_add(wallet_t) == Some(resources)
            && i128::from(f.ledger.settlement_atoms) * SCALE >= resources,
        Fault::Backing
    );
    f.check_backing()?;
    a.risk.isolated_default = false;
    a.risk.settlement_status = 0;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    emit!(WaveReconciled {
        market,
        epoch: 2,
        old_revision: revision,
        new_revision: a.risk.risk_policy_version,
        current_price: snap.price,
        current_index: snap.index,
        remaining_sources: expected,
        protected,
        ordinary
    });
    Ok(())
}
