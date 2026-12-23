// GPR10. The early tier consists of all one-lot shorts surviving G1.
// Exactly one new short entered after the cut. There is no tie inside
// the partially reduced tier. Refuse every other shape.
const OLD_LONG: Location = Location {
    side: 0,
    page: 0,
    offset: 3,
};
const OLD_SHORT: Location = Location {
    side: 1,
    page: 0,
    offset: 6,
};

fn ordinary(ip: &Isolated, r: &ExecutionRecord, l: &RiskLayout) -> Result<Position> {
    require!(
        ip.closed == 0
            && ip.version == VERSION
            && ip.fraction() == 0
            && ip.core.market == l.market
            && !ip.historical
            && ip.reserved_face == 0
            && ip.locked_units == 0
            && ip.credit_epoch == 0
            && !ip.core.has_orders()
            && ip.core.reservations == 0
            && r.version == VERSION
            && r.indexed == 1
            && r.financial
                == key(&[
                    b"iso",
                    ip.margin.as_ref(),
                    &l.market.to_le_bytes(),
                    &ip.sub_id.to_le_bytes()
                ]),
        Fault::Obligation
    );
    let p = ip.core.financial()?;
    require!(
        p.trading == 0 && p.funding == 0 && p.checkpoint == 0 && p.q != 0,
        Fault::Obligation
    );
    r.checked_old(contribution(p, ip.cash, 0)?, l)?;
    Ok(p)
}

fn early(ip: &Isolated, r: &ExecutionRecord, l: &RiskLayout) -> Result<i128> {
    let p = ordinary(ip, r, l)?;
    // Cold positions still show 120. Effective basis after G1 is 88.
    let (cash, gen, basis, loc) = match p.q {
        1 => (55, 1, 120, OLD_LONG),
        2 => (22, 2, 176, OLD_LONG),
        -1 => (23, 1, -120, OLD_SHORT),
        _ => return Err(Fault::Obligation.into()),
    };
    require!(
        ip.cash == cash
            && p.basis == basis * SCALE
            && r.cohort_generation == gen
            && r.checked_old(contribution(p, ip.cash, 0)?, l)? == Some(loc),
        Fault::StaleMembership
    );
    Ok(p.q)
}

#[inline(never)]
fn owner(a: &Accounts, j: usize, domain: Address, kind: u8) -> Result<Address> {
    let m: Margin = a.read(j)?;
    require!(
        m.version == VERSION
            && m.mode == 0
            && m.kind == kind
            && m.closed == 0
            && m.home_shard == 0
            && m.reserved == 0
            && m.domain == domain
            && *a.views[j].address() == key(&[b"margin", m.owner.as_ref(), &m.id.to_le_bytes()]),
        Fault::Mode
    );
    Ok(m.owner)
}
#[inline(never)]
fn check_pages(a: &mut Accounts, c: &mut OffsetWave, begin: bool) -> Result<()> {
    for (i, l) in [OLD_LONG, OLD_LONG, OLD_SHORT, OLD_SHORT]
        .into_iter()
        .enumerate()
    {
        let sh = (i % 2) as u16;
        let j = a.witness(l.address(c.layout.market, sh).0, Fault::MissingPreparedPage)?;
        let (_, cell) = ticks::read_cell(&a.views[j], &c.layout, sh, l)?;
        require!(
            cell.generation == 2 && cell.members > 0,
            Fault::StaleMembership
        );
        let bytes = a.views[j].try_borrow()?;
        let stamp = u64::from_le_bytes(
            bytes[bytes.len() - 8..]
                .try_into()
                .map_err(|_| Fault::RiskLayout)?,
        );
        if begin {
            c.evidence.stamps[i] = stamp;
        }
        require!(c.evidence.stamps[i] == stamp, Fault::StaleMembership);
    }
    Ok(())
}

#[inline(never)]
fn review(a: &mut Accounts, c: &mut OffsetWave, late: Address) -> Result<()> {
    require!(
        a.views.len() > 4 && (a.views.len() - 4) % 3 == 0,
        Fault::IncompletePortfolio
    );
    let e = &mut c.evidence;
    for i in (4..a.views.len()).step_by(3) {
        let o = owner(a, i, c.layout.domain, 0)?;
        let ip: Isolated = a.read(i + 1)?;
        let r: ExecutionRecord = a.read(i + 2)?;
        require!(
            o != late
                && o.as_ref() > e.last_owner.as_ref()
                && ip.margin == *a.views[i].address()
                && r.financial == *a.views[i + 1].address()
                && key(&[b"exec", r.financial.as_ref()]) == *a.views[i + 2].address(),
            Fault::IncompletePortfolio
        );
        let q = early(&ip, &r, &c.layout)?;
        e.reviewed = e.reviewed.checked_add(1).ok_or(Fault::Arithmetic)?;
        require!(
            e.reviewed <= e.group_members + e.group_members / 3,
            Fault::IncompletePortfolio
        );
        e.reviewed_short += u32::from(q < 0);
        e.reviewed_extra += u32::from(q == 2);
        e.last_owner = o;
    }
    Ok(())
}

// Authenticate, revalue and move the two exceptional accounts using the
// ordinary risk membership machinery before retiring the four old cells.
#[inline(never)]
fn pivot(
    a: &mut Accounts,
    c: &OffsetWave,
    addr: Address,
    receiver: bool,
    s: Snapshot,
    expected: i128,
    award: i128,
    locked: i128,
) -> Result<u64> {
    let i = a.lookup(addr, true, Fault::DefaultEvidenceRequired)?;
    let mut ip: Isolated = a.read(i)?;
    let j = a.lookup(key(&[b"exec", addr.as_ref()]), true, Fault::StaleMembership)?;
    let mut r: ExecutionRecord = a.read(j)?;
    require!(r.financial == addr, Fault::StaleMembership);
    let o = a.witness(ip.margin, Fault::Mode)?;
    let who = owner(
        a,
        o,
        c.layout.domain,
        if receiver { backstop::BACKSTOP } else { 0 },
    )?;
    let p = ordinary(&ip, &r, &c.layout)?;
    require!(
        p.q == expected && p.basis == 88 * SCALE * p.q,
        Fault::Obligation
    );
    let equity =
        rivalt_v03_core::risk::portfolio_funded(ip.funded_units()?, 0, &[(c.layout.market, p, s)])
            .map_err(|_| Fault::Arithmetic)?;
    let old_cash = ip.cash;
    let (post, cash) = if receiver {
        let e = &c.evidence;
        let cap = a.witness(
            key(&[b"backstop_cap", ip.margin.as_ref(), &e.market.to_le_bytes()]),
            Fault::MakerBinding,
        )?;
        let lane: BackstopCapacity = a.read(cap)?;
        require!(
            lane.version == VERSION
                && lane.active == 1
                && lane.reserved_base == 0
                && lane.market == e.market
                && lane.margin == ip.margin
                && lane.position == addr
                && ip.sub_id == 0
                && e.generation == ip.core.generation
                && e.record_sequence == r.sequence
                && e.position == addr
                && e.cash == ip.cash
                && i128::from(e.q) == p.q
                && equity.equity < 0
                && i128::from(ip.cash) == 30 * p.q,
            Fault::DefaultEvidenceRequired
        );
        (Position::default(), 0)
    } else {
        require!(
            who == c.evidence.late_owner
                && p.q < -1
                && equity.surplus_bps > 0
                && p.q * s.price >= p.basis
                && r.cohort_generation == 2
                && r.checked_old(contribution(p, ip.cash, 0)?, &c.layout)? == Some(OLD_SHORT),
            Fault::IneligibleAdlPair
        );
        let mut next = p
            .fill(-1 - p.q, s.price, s.index)
            .map_err(|_| Fault::Arithmetic)?;
        require!(
            next.q == -1 && next.trading == (88 * SCALE - s.price) * (-p.q - 1),
            Fault::Backing
        );
        next.basis = -s.price;
        next.trading = award;
        require!(
            rivalt_v03_core::risk::portfolio_funded(
                ip.funded_units()?,
                0,
                &[(c.layout.market, next, s)]
            )
            .map_err(|_| Fault::Arithmetic)?
            .surplus_bps
                > 0,
            Fault::IneligibleAdlPair
        );
        (next, ip.cash)
    };
    let mv = Movement::plan(a, &c.layout, &r, &ip, post, cash)?;
    r.set_location(apply_movements(a, &c.layout, &[(0, mv)])?[0]);
    ip.core.apply_proven(post)?;
    ip.cash = cash;
    if !receiver {
        ip.historical = true;
        ip.credit_epoch = 2;
        ip.reserved_face = award;
        ip.locked_units = locked;
    }
    advance(&mut r.sequence)?;
    a.write(i, &ip)?;
    a.write(j, &r)?;
    Ok(old_cash - cash)
}

#[inline(never)]
fn freeze(a: &mut Accounts, c: &OffsetWave, n: i128, m: i128) -> Result<u64> {
    let mut totals = [(0i128, 0i128, 0i128); 2];
    for (side, l) in [OLD_LONG, OLD_SHORT].into_iter().enumerate() {
        for shard in 0..2 {
            let i = a.page(c.layout.market, shard, l)?;
            let (cell, _) = ticks::frozen_cell(&a.views[i], &c.layout, shard, l, 2)?;
            let cash = i128::from(ticks::recovery_atoms(&a.views[i], l)?);
            let count = i128::from(cell.members);
            require!(
                count > 0 && count <= n && cash <= 23 * n && cell.cash == (cash * SCALE) as u128,
                Fault::Backing
            );
            if side == 0 {
                require!(
                    (cell.q == count || cell.q == count + 1)
                        && cash == 23 * count - (cell.q - count)
                        && cell.w == (88 * cell.q - cash) * SCALE,
                    Fault::Backing
                );
            } else {
                require!(
                    cell.q == -count && cash == 23 * count && cell.w == -135 * count * SCALE,
                    Fault::Backing
                );
            }
            totals[side].0 += count;
            totals[side].1 += cell.q;
            totals[side].2 += cash;
            require!(
                ticks::retire_cell(&mut a.views[i], &c.layout, shard, l, cell)? == 3,
                Fault::StaleMembership
            );
        }
    }
    require!(
        totals == [(n, n + 1, 23 * n - 1), (m, -m, 23 * m)],
        Fault::IncompletePortfolio
    );
    Ok(totals[0].2 as u64)
}

#[event]
pub struct MatchedAtMark {
    pub market: u32,
    pub matched: i128,
    pub mark: i128,
    pub prior: i128,
    pub gross: i128,
    pub collected: i128,
    pub written_off: i128,
    pub reduced_claims: i128,
    pub dust: i128,
    pub remaining_lock: i128,
    pub new_revision: u64,
}

#[inline(never)]
fn seal_offset(a: &mut Accounts, c: &mut OffsetWave, wallet: Address) -> Result<()> {
    let f = &c.funds;
    let e = &c.evidence;
    let n = i128::from(e.group_members);
    let m = n / 3;
    let need = 2 * n + 1;
    let large = need + 1 - m;
    let g = &c.prior;
    require!(
        i128::from(e.reviewed) == n + m
            && i128::from(e.reviewed_short) == m
            && e.reviewed_extra == 1
            && e.group_lots == n + 1
            && e.q as i128 == n
            && e.deficit > 0
            && g.budget.checked_sub(g.redeemed) == Some(24 * m * SCALE)
            && g.remaining == 24 * m * SCALE
            && g.outstanding == 32 * m * SCALE
            && g.seal_price == 88 * SCALE
            && g.seal_index == 0,
        Fault::IncompletePortfolio
    );
    let snap = c
        .risk
        .current_snapshot(orders::now()?, c.market_state.revision)?;
    // Fully insolvent at the LIVE mark, including the receiver at 58.
    require!(
        snap.price > 0
            && snap.price < 58 * SCALE
            && snap.price % SCALE == 0
            && snap.index == 0
            && snap.maintenance_bps <= 500,
        Fault::NoVerifiedDeficit
    );
    let difference = 88 * SCALE - snap.price;
    let gross = (need + 1) * difference;
    let expected = (53 * n - 1) * SCALE + difference;
    require!(
        oldest_first(need, m, large) == Some((m, large - 1)) && gross > expected,
        Fault::IneligibleAdlPair
    );
    let (small, big, lock, dust) = apportion(expected, m, large).ok_or(Fault::Arithmetic)?;
    require!(
        f.journal.funding_epoch == c.risk.funding_epoch
            && f.journal.gross_drawn == f.journal.limit_atoms
            && f.journal.refund_units == 0
            && f.insurance_vault.amount() >= f.insurance.funded
            && !f.settlement.ineligible
            && f.settlement.pool_subatoms == 0
            && f.settlement.dust_subatoms == 0,
        Fault::InsuranceLimit
    );
    let count = census(a, *f.market.address(), f.settlement.review_offset)?;
    require!(i128::from(count) == n + m + 3, Fault::IncompletePortfolio);
    let mut flat = 0i128;
    for i in 0..FEE_COUNTER_COUNT {
        let idx = a.witness(
            key(&[b"fee_counter", f.market.address().as_ref(), &[i]]),
            Fault::Backing,
        )?;
        let fc: FeeCounter = a.read(idx)?;
        flat = flat.checked_add(fc.flat_delta).ok_or(Fault::Arithmetic)?;
    }
    require!(flat == f.settlement.paid_before, Fault::Backing);
    let b = *a.views.get(4).ok_or(Fault::IncompletePortfolio)?.address();
    let before = f.check_backing()?;
    let cross = recovery::collect_peer(
        a,
        *f.domain.address(),
        f.domain.id,
        f.market.id,
        wallet,
        snap,
    )?;
    require!(
        i128::from(cross) * SCALE == difference,
        Fault::IncompletePortfolio
    );
    let receiver = pivot(a, c, e.position, true, snap, n, 0, 0)?;
    pivot(a, c, b, false, snap, -large, big, lock)?;
    let grouped = freeze(a, c, n, m)?;
    a.finish()?;
    let total = grouped + receiver + cross;
    let loss = (n + 1) * difference - i128::from(grouped) * SCALE + n * difference
        - i128::from(receiver) * SCALE;
    let cut = m * (difference - small) + (large * difference - big);
    require!(
        total as i128 * SCALE == expected
            && gross == expected + loss
            && cut == loss + dust
            && m * small + big + dust == expected,
        Fault::Backing
    );
    let f = &mut c.funds;
    f.ledger.active_atoms = f
        .ledger
        .active_atoms
        .checked_sub(total)
        .ok_or(Fault::Backing)?;
    f.ledger.settlement_atoms = f
        .ledger
        .settlement_atoms
        .checked_add(total)
        .ok_or(Fault::Backing)?;
    advance(&mut f.ledger.sequence)?;
    f.settlement.dust_subatoms = dust as u128;
    f.settlement.review_offset = f
        .settlement
        .review_offset
        .checked_sub(count - 2)
        .ok_or(Fault::Arithmetic)?;
    advance(&mut f.settlement.sequence)?;
    require!(
        before == f.check_backing()?
            && i128::from(f.ledger.settlement_atoms) * SCALE >= expected + g.remaining,
        Fault::Backing
    );
    let e = &mut c.evidence;
    e.progress_step = 10;
    e.seal_price = snap.price;
    e.seal_index = snap.index;
    e.face = gross;
    e.budget = expected - dust;
    e.outstanding = m * difference;
    e.remaining = m * small;
    e.per_short = small;
    e.wave_receiver = b;
    e.extinguished = loss;
    e.cut_units = cut;
    e.dust_units = dust;
    c.risk.isolated_default = false;
    c.risk.settlement_status = 0;
    advance(&mut c.risk.risk_policy_version)?;
    advance(&mut c.risk.sequence)?;
    emit!(MatchedAtMark {
        market: e.market,
        matched: need,
        mark: snap.price,
        prior: g.remaining,
        gross,
        collected: expected,
        written_off: loss,
        reduced_claims: cut,
        dust,
        remaining_lock: lock,
        new_revision: c.risk.risk_policy_version
    });
    Ok(())
}

#[inline(never)]
pub(crate) fn offset_wave(
    ctx: &mut Context<OffsetWave>,
    mode: u8,
    cursor: u32,
    revision: u64,
    sequence: u64,
    late: Address,
    wallet: Address,
) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let e = &mut c.evidence;
    require!(
        orders::now()?.time < c.role.expiry
            && solana_instruction::syscalls::get_stack_height() == 1,
        Fault::Authority
    );
    require!(
        recovery::enabled(c.layout.market)
            && c.layout.shards == 2
            && c.layout.tick_width == 20_500_000
            && c.risk.default_epoch == 2
            && c.risk.settlement_status == 1
            && c.risk.has_isolated_default()
            && c.risk.cross_holds == 0
            && c.risk.risk_policy_version == revision
            && e.epoch == 2
            && e.policy_revision == revision
            && e.progress_step == 0
            && e.face == 0
            && e.group_members % 3 == 0
            && (3..=100000).contains(&e.group_members)
            && e.market == c.layout.market
            && e.domain == c.layout.domain
            && e.version == VERSION
            && c.prior.version == VERSION
            && c.prior.market == e.market
            && c.prior.epoch == 1
            && c.prior.domain == e.domain,
        Fault::DefaultEpoch
    );
    require!(
        cursor == e.reviewed && (mode != 2 || sequence == c.risk.sequence),
        Fault::StaleMembership
    );
    if mode == 0 {
        e.reviewed = 0;
        e.reviewed_extra = 0;
        e.reviewed_short = 0;
        e.last_owner = Address::default();
        e.late_owner = late;
    }
    require!(late == e.late_owner, Fault::IncompletePortfolio);
    check_pages(&mut a, c, mode == 0)?;
    if mode == 2 {
        return seal_offset(&mut a, c, wallet);
    }
    require!(mode <= 1, Fault::Amount);
    review(&mut a, c, late)
}

// Project a retired member exactly once. The two awards remain distinct
// budgets. A user withdrawal never converts a subatom remainder to cash.
fn receipt_for(a: &mut Accounts, l: &RiskLayout, epoch: u64) -> Result<(usize, DefaultCase)> {
    let j = a.lookup(
        key(&[
            b"default_case",
            l.domain.as_ref(),
            &l.market.to_le_bytes(),
            &epoch.to_le_bytes(),
        ]),
        true,
        Fault::DefaultEpoch,
    )?;
    let e: DefaultCase = a.read(j)?;
    require!(
        e.version == VERSION
            && e.domain == l.domain
            && e.market == l.market
            && e.epoch == epoch
            && e.budget > 0,
        Fault::DefaultEpoch
    );
    Ok((j, e))
}

#[inline(never)]
pub(crate) fn resolve_member(ctx: &mut Context<ManageClaim>, amount: u64) -> Result<()> {
    let mut a = Accounts::new(ctx.remaining_accounts()?)?;
    let c = &mut ctx.accounts;
    let l = &c.layout;
    let r = &mut c.record;
    require!(
        recovery::enabled(l.market)
            && c.risk.default_epoch == 2
            && c.risk.settlement_status == 0
            && c.margin.mode == 0
            && c.margin.kind == 0
            && c.margin.reserved == 0
            && l.shards == 2,
        Fault::DefaultRestricted
    );
    let idx = a.lookup(r.financial, true, Fault::Backing)?;
    let mut ip: Isolated = a.read(idx)?;
    let (second, mut e) = receipt_for(&mut a, l, 2)?;
    require!(
        e.progress_step == 10
            && ip.margin == *c.margin.address()
            && ip.closed == 0
            && ip.core.market == l.market
            && ip.version == VERSION
            && r.market == l.market
            && ip.fraction() == 0
            && ip.core.reservations == 0
            && !ip.core.has_orders()
            && r.financial
                == key(&[
                    b"iso",
                    ip.margin.as_ref(),
                    &l.market.to_le_bytes(),
                    &ip.sub_id.to_le_bytes()
                ]),
        Fault::Backing
    );
    let large = r.financial == e.wave_receiver;
    if amount == 0 {
        require!(r.indexed == 1 && !large, Fault::StaleMembership);
        let q = early(&ip, r, l)?;
        let loc = if q > 0 { OLD_LONG } else { OLD_SHORT };
        let j = a.witness(loc.address(l.market, r.shard).0, Fault::MissingPreparedPage)?;
        let (_, cell) = ticks::read_cell(&a.views[j], l, r.shard, loc)?;
        require!(cell.generation == 3, Fault::StaleMembership);
        let mut p = Position::default();
        if q < 0 {
            let (first, mut g) = receipt_for(&mut a, l, 1)?;
            let face = 88 * SCALE - e.seal_price;
            require!(
                g.remaining >= 24 * SCALE
                    && g.outstanding >= 32 * SCALE
                    && e.remaining >= e.per_short
                    && e.outstanding >= face,
                Fault::Backing
            );
            g.remaining -= 24 * SCALE;
            g.outstanding -= 32 * SCALE;
            e.remaining -= e.per_short;
            e.outstanding -= face;
            p.trading = 24 * SCALE + e.per_short;
            ip.historical = true;
            ip.credit_epoch = 2;
            ip.reserved_face = p.trading;
            a.write(first, &g)?;
            a.write(second, &e)?;
        } else {
            ip.cash = 0;
        }
        ip.core.apply_proven(p)?;
        r.set_location(None);
    } else {
        let now = orders::now()?;
        require!(
            solana_instruction::syscalls::get_stack_height() == 1
                && (*c.signer.address() == c.margin.owner
                    || (*c.signer.address() == c.margin.delegate
                        && c.margin.delegate_flags & 4 != 0
                        && now.time < c.margin.delegate_expiry)),
            Fault::Authority
        );
        let snap = c.risk.ordinary_snapshot(now, c.market_state.revision)?;
        let mut p = ip.core.financial()?;
        let payment = i128::from(amount) * SCALE;
        require!(
            ip.credit_epoch == 2
                && ip.historical
                && ip.reserved_face == p.trading
                && ip.locked_units >= 0
                && p.trading - ip.locked_units >= payment
                && p.funding == 0
                && p.checkpoint == 0
                && (p.q == 0 || (large && p.q == -1 && p.basis == -snap.price && snap.index == 0)),
            Fault::Obligation
        );
        let mut old = 0;
        if !large {
            let (first, mut g) = receipt_for(&mut a, l, 1)?;
            old = payment.min((p.trading - e.per_short).max(0));
            g.redeemed = g.redeemed.checked_add(old).ok_or(Fault::Arithmetic)?;
            require!(g.redeemed <= g.budget - g.remaining, Fault::Backing);
            a.write(first, &g)?;
        }
        e.redeemed = e
            .redeemed
            .checked_add(payment - old)
            .ok_or(Fault::Arithmetic)?;
        require!(e.redeemed <= e.budget - e.remaining, Fault::Backing);
        a.write(second, &e)?;
        p.trading -= payment;
        let cash = ip.cash.checked_add(amount).ok_or(Fault::Arithmetic)?;
        let mv = Movement::plan(&mut a, l, r, &ip, p, cash)?;
        r.set_location(apply_movements(&mut a, l, &[(0, mv)])?[0]);
        ip.cash = cash;
        ip.core.apply_proven(p)?;
        ip.reserved_face = p.trading;
        if p.trading == 0 {
            ip.credit_epoch = 0;
            ip.historical = false;
        }
        c.ledger.settlement_atoms = c
            .ledger
            .settlement_atoms
            .checked_sub(amount)
            .ok_or(Fault::Backing)?;
        c.ledger.active_atoms = c
            .ledger
            .active_atoms
            .checked_add(amount)
            .ok_or(Fault::Backing)?;
        advance(&mut c.ledger.sequence)?;
    }
    a.finish()?;
    advance(&mut r.sequence)?;
    advance(&mut c.margin.sequence)?;
    a.write(idx, &ip)
}
