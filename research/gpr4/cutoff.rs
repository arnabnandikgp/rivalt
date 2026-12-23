use super::settlement::DefaultCase;

// The live stripe excludes both a captured flat amount (shard.paid_before)
// and the sealed slice carried in an open position's trading field.
pub(super) fn post(
    counter: &mut FeeCounter,
    risk: &MarketRiskEntry,
    source: &mut Isolated,
    next: Position,
) -> Result<()> {
    let prior = source.core.financial()?;
    let target = risk
        .default_epoch
        .checked_add(u64::from(risk.settlement_status == 0))
        .ok_or(Fault::Arithmetic)?;
    let (before, old) = class(prior);
    let (after, mut new) = class(next);
    if source.reserved_face > 0 {
        // One tagged open award per position. No loss netting or new gain
        // merged into it. Check the mark again in the actual fill planner.
        require!(
            prior.q != 0 && prior.trading == next.trading && next.funding == 0 && prior.trading > 0,
            Fault::DefaultRestricted
        );
        if next.q.signum() != prior.q.signum() {
            source.locked_units = 0;
        } else if next.q.abs() < prior.q.abs() {
            let weighted = source
                .locked_units
                .checked_mul(next.q.abs())
                .ok_or(Fault::Arithmetic)?;
            require!(weighted % prior.q.abs() == 0, Fault::Obligation);
            source.locked_units = weighted / prior.q.abs();
        }
        new = 0;
    } else {
        require!(source.historical == (old > 0), Fault::Backing);
        require!(
            old == 0 || source.credit_epoch == target,
            Fault::DefaultRestricted
        );
        source.historical = new > 0;
        source.credit_epoch = if new > 0 { target } else { 0 };
    }
    counter.review_delta = counter
        .review_delta
        .checked_add(delta(before != 0, after != 0))
        .ok_or(Fault::Arithmetic)?;
    counter.flat_delta = counter
        .flat_delta
        .checked_add(new - old)
        .ok_or(Fault::Arithmetic)?;
    counter.quantum = gcd(counter.quantum, new);
    Ok(())
}

fn case(
    accounts: &mut Accounts,
    domain: Address,
    market: u32,
    epoch: u64,
) -> Result<(usize, DefaultCase)> {
    let address = key(&[
        b"default_case",
        domain.as_ref(),
        &market.to_le_bytes(),
        &epoch.to_le_bytes(),
    ]);
    let i = accounts.lookup(address, true, Fault::DefaultEpoch)?;
    let c: DefaultCase = accounts.read(i)?;
    require!(
        c.version == VERSION && c.domain == domain && c.market == market && c.epoch == epoch,
        Fault::DefaultEpoch
    );
    Ok((i, c))
}

struct RowCut {
    record: usize,
    position: usize,
    gain: i128,
    debit: u64,
}

struct Cut {
    flat: i128,
    quantum: i128,
    face: i128,
    collected: u64,
    live: Vec<RowCut>,
}

#[inline(never)]
fn audit(
    a: &TakePositions,
    accounts: &mut Accounts,
    shard: &SettlementShard,
    snap: Snapshot,
    deficit: i128,
) -> Result<Cut> {
    // LOAD_STRIPES
    require!(
        !shard.ineligible && count >= 2 && face >= 0,
        Fault::Obligation
    );
    let mut cut = Cut {
        flat: face,
        quantum,
        face,
        collected: 0,
        live: Vec::new(),
    };
    let mut net = i128::from(a.position.core.q);
    for i in 0..accounts.views.len() {
        let v = &accounts.views[i];
        if v.owner() != &ID
            || v.data_len() < 8
            || v.try_borrow()?[..8] != *ExecutionRecord::DISCRIMINATOR
        {
            continue;
        }
        let address = *v.address();
        let j = accounts.witness(address, Fault::Backing)?;
        let r: ExecutionRecord = accounts.read(j)?;
        require!(
            r.version == VERSION
                && r.market == a.market.id
                && r.cross == 0
                && r.domain == *a.domain.address()
                && r.financial != *a.position.address()
                && r.financial != *a.receiver_position.address()
                && address == key(&[b"exec", r.financial.as_ref()]),
            Fault::Backing
        );
        let idx = accounts.witness(r.financial, Fault::Backing)?;
        let ip: Isolated = accounts.read(idx)?;
        require!(
            ip.closed == 0
                && ip.version == VERSION
                && ip.core.market == a.market.id
                && !ip.historical
                && r.financial
                    == key(&[
                        b"iso",
                        ip.margin.as_ref(),
                        &a.market.id.to_le_bytes(),
                        &ip.sub_id.to_le_bytes()
                    ]),
            Fault::Backing
        );
        old_membership(accounts, &a.layout, &r, &ip)?;
        let p = ip.core.financial()?;
        // Only continuing open trading PnL with no other unsettled category.
        require!(
            p.q != 0
                && p.trading == 0
                && p.funding == 0
                && p.q.checked_mul(snap.index) == Some(p.checkpoint)
                && !ip.core.has_orders()
                && ip.core.reservations == 0,
            Fault::Obligation
        );
        let gain = p.open(snap.price).map_err(|_| Fault::Arithmetic)?;
        require!(
            p.q != -i128::from(a.position.core.q) || gain < deficit,
            Fault::IneligibleAdlPair
        );
        let debit = (-gain).max(0);
        require!(
            debit % SCALE == 0 && debit <= i128::from(ip.cash) * SCALE,
            Fault::Backing
        );
        let debit = (debit / SCALE) as u64;
        cut.collected = cut.collected.checked_add(debit).ok_or(Fault::Arithmetic)?;
        cut.face = cut.face.checked_add(gain.max(0)).ok_or(Fault::Arithmetic)?;
        cut.live.push(RowCut {
            record: j,
            position: idx,
            gain: gain.max(0),
            debit,
        });
        net = net.checked_add(p.q).ok_or(Fault::Arithmetic)?;
    }
    require!(
        cut.live.len() as i64 + 1 == count && net == 0 && cut.face > 0,
        Fault::Obligation
    );
    Ok(cut)
}

#[inline(never)]
fn apply_cut(
    a: &TakePositions,
    accounts: &mut Accounts,
    snap: Snapshot,
    receipt: &DefaultCase,
    row: &RowCut,
) -> Result<()> {
    let mut ip: Isolated = accounts.read(row.position)?;
    let mut r: ExecutionRecord = accounts.read(row.record)?;
    let mut next = ip.core.financial()?;
    let cash = ip.cash.checked_sub(row.debit).ok_or(Fault::Backing)?;
    if row.gain > 0 {
        next.trading = exact(receipt.face, receipt.budget, row.gain).ok_or(Fault::Obligation)?;
        require!(next.trading % SCALE == 0, Fault::Obligation);
        ip.historical = true;
        ip.credit_epoch = receipt.epoch;
        ip.reserved_face = row.gain;
        ip.locked_units = next.trading;
    }
    next.basis = next.q.checked_mul(snap.price).ok_or(Fault::Arithmetic)?;
    let h = contribution(next, cash, ip.fraction())?
        .surplus_bps(snap)
        .map_err(|_| Fault::Arithmetic)?;
    require!(h > 0, Fault::NotLiquidatable);
    if row.gain == 0 && row.debit == 0 {
        return Ok(());
    }
    let movement = Movement::plan(accounts, &a.layout, &r, &ip, next, cash)?;
    let locations = apply_movements(accounts, &a.layout, &[(0, movement)])?;
    r.set_location(locations[0]);
    advance(&mut r.sequence)?;
    ip.core.apply_proven(next)?;
    ip.cash = cash;
    accounts.write(row.record, &r)?;
    accounts.write(row.position, &ip)
}

#[inline(never)]
pub(super) fn seal(
    a: &mut TakePositions,
    accounts: &mut Accounts,
    shard: &mut SettlementShard,
    fund: &mut InsuranceAccounts,
    vault: &mut Account<TokenAccount>,
    ledger_shard: u16,
    value: TakeoverValue,
    policy: MarketPolicy,
    carry: i128,
    snap: Snapshot,
    extra_cash: &mut u64,
) -> Result<(ClosureAllocation, i128, u64)> {
    require!(
        a.risk.settlement_status == 1
            && a.risk.has_isolated_default()
            && a.risk.cross_holds == 0
            && shard.pool_subatoms == 0
            && shard.dust_subatoms == 0
            && value.equity < 0
            && a.receiver_position.core.clear()
            && carry == 0,
        Fault::DefaultEpoch
    );
    let (idx, mut receipt) = case(
        accounts,
        *a.domain.address(),
        a.market.id,
        a.risk.default_epoch,
    )?;
    require!(
        receipt.position == *a.position.address()
            && receipt.generation == a.position.core.generation
            && receipt.face == 0
            && receipt.policy_revision == policy.revision,
        Fault::DefaultEpoch
    );
    let mut plan = value
        .allocate(policy, 0, carry)
        .map_err(|_| Fault::Arithmetic)?;
    let debt = plan.required_insurance_units;
    let cut = audit(a, accounts, shard, snap, debt)?;
    let pool = plan
        .pool_units
        .checked_add(i128::from(cut.collected) * SCALE)
        .ok_or(Fault::Arithmetic)?;
    require!(
        debt == -value.equity
            && plan.trader_flat.trading == -debt
            && plan.trader_flat.funding == 0
            && pool.checked_add(debt) == Some(cut.face),
        Fault::Backing
    );
    let before = fund.balances(a.market.id, ledger_shard, vault, 0)?;
    let atoms = before
        .drawable_atoms(a.risk.funding_epoch)
        .map_err(|_| Fault::InsuranceLimit)?;
    let insured = atoms.checked_mul(SCALE).ok_or(Fault::Arithmetic)?;
    require!(
        insured >= 0 && insured < debt && before.refund_units == 0,
        Fault::InsuranceLimit
    );
    let budget = pool.checked_add(insured).ok_or(Fault::Arithmetic)?;
    require!(
        budget > 0 && cut.face - budget == debt - insured,
        Fault::Backing
    );
    let divisor = (cut.face / gcd(cut.face, budget))
        .checked_mul(SCALE)
        .ok_or(Fault::Arithmetic)?;
    require!(
        cut.flat == 0 || (cut.quantum > 0 && cut.quantum % divisor == 0),
        Fault::Obligation
    );
    receipt.seal_price = snap.price;
    receipt.seal_index = snap.index;
    receipt.face = cut.face;
    receipt.budget = budget;
    receipt.outstanding = cut.face;
    receipt.remaining = budget;
    for row in &cut.live {
        apply_cut(a, accounts, snap, &receipt, row)?;
    }
    let draw = if insured > 0 {
        let (_, drawn, _) = before
            .reserve(insured, a.risk.funding_epoch)
            .map_err(|_| Fault::InsuranceLimit)?;
        let movement = fund.transfer(&a.domain, vault, before, drawn, drawn, insured)?;
        require!(
            i128::from(movement.draw) == atoms && movement.refund == 0,
            Fault::Backing
        );
        movement.draw
    } else {
        0
    };
    accounts.write(idx, &receipt)?;
    // Never add a prior budget to ordinary available settlement.
    shard.paid_before = shard
        .paid_before
        .checked_add(cut.flat)
        .ok_or(Fault::Arithmetic)?;
    *extra_cash = cut.collected;
    plan.trader_flat = Position::default();
    plan.pool_units = budget;
    plan.required_insurance_units = 0;
    a.risk.isolated_default = false;
    a.risk.settlement_status = 0;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    Ok((plan, insured, draw))
}

pub(super) fn convert(
    accounts: &mut Accounts,
    c: &ManageClaim,
    ip: &mut Isolated,
    requested: u64,
) -> Result<()> {
    let (check, trading) = class(ip.core.financial()?);
    require!(
        check == 0
            && trading > 0
            && ip.locked_units == 0
            && ip.core.reservations == 0
            && !ip.core.has_orders(),
        Fault::Obligation
    );
    let (idx, mut receipt) = case(accounts, c.ledger.domain, c.market.id, ip.credit_epoch)?;
    let raw = if ip.reserved_face > 0 {
        ip.reserved_face
    } else {
        trading
    };
    let net = exact(receipt.face, receipt.budget, raw).ok_or(Fault::Backing)?;
    require!(
        net > 0
            && net % SCALE == 0
            && net <= receipt.remaining
            && raw <= receipt.outstanding
            && (ip.reserved_face == 0 || net == trading),
        Fault::Backing
    );
    require!(i128::from(requested) * SCALE == net, Fault::Obligation);
    receipt.outstanding -= raw;
    receipt.remaining -= net;
    require!(
        (receipt.outstanding == 0) == (receipt.remaining == 0),
        Fault::Backing
    );
    accounts.write(idx, &receipt)?;
    let (i, mut shard) = withdrawal::settlement_shard(accounts, c.ledger.domain, c.market.id)?;
    // Stage only inside this exact full-payment instruction. The ordinary pay
    // planner drains this temporary amount before the transaction commits.
    shard.pool_subatoms = shard
        .pool_subatoms
        .checked_add(net as u128)
        .ok_or(Fault::Backing)?;
    accounts.write(i, &shard)?;
    ip.core.trading = net;
    ip.reserved_face = 0;
    Ok(())
}
