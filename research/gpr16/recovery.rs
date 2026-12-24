//! GPR16 bounded fresh market. The current position and its risk membership
//! always commit together. Only funded, non-margin rights can be deferred.
use super::*;
use rivalt_v03_core::{
    resolution::{DrawBudget, InsuranceBalances},
    risk::portfolio_funded,
    SCALE,
};
pub(super) const ID16: u32 = 14;
const N: usize = 8;

impl SettlementShard {
    pub(super) fn observe(&mut self, id: Address, kind: u8, old: i128, new: i128) -> Result<()> {
        require!(id != Address::default(), Fault::Alias);
        let i = if let Some(i) = self.participants.iter().position(|x| *x == id) {
            require!(
                self.kinds[i] == kind && (self.opened[i] == 0) == (old == 0),
                Fault::StaleMembership
            );
            i
        } else {
            require!(old == 0, Fault::StaleMembership);
            let i = self
                .participants
                .iter()
                .position(|x| *x == Address::default())
                .ok_or(Fault::Capacity)?;
            self.participants[i] = id;
            self.kinds[i] = kind;
            i
        };
        if new == 0 {
            self.opened[i] = 0;
        } else if old.signum() != new.signum() {
            require!(self.receipts[i] == 0, Fault::Obligation);
            advance(&mut self.priority)?;
            self.opened[i] = self.priority;
        }
        Ok(())
    }
}

// One complete, flat payment. No earlier right enters the current denominator.
#[inline(never)]
pub(super) fn redeem(
    pages: &mut Accounts,
    c: &ManageClaim,
    ip: &mut Isolated,
    requested: u64,
    minimum: u64,
) -> Result<()> {
    let (idx, mut book) = withdrawal::settlement_shard(pages, *c.domain.address(), ID16)?;
    let i = book
        .participants
        .iter()
        .position(|x| *x == c.record.financial)
        .ok_or(Fault::IncompletePortfolio)?;
    let amount = book.receipts[i];
    if c.risk.settlement_status != 0 {
        require!(
            amount > 0 && ip.core.clear() && amount == requested,
            Fault::DefaultRestricted
        );
    }
    if amount == 0 {
        return Ok(());
    }
    require!(
        ip.core.q == 0
            && !ip.core.has_orders()
            && ip.core.reservations == 0
            && requested == minimum
            && minimum >= amount
            && ip.core.funding == 0
            && ip.core.trading >= 0,
        Fault::Obligation
    );
    let credit = i128::from(amount) * SCALE;
    book.receipts[i] = 0;
    book.pool_subatoms = book
        .pool_subatoms
        .checked_add(credit as u128)
        .ok_or(Fault::Arithmetic)?;
    ip.core.trading = ip
        .core
        .trading
        .checked_add(credit)
        .ok_or(Fault::Arithmetic)?;
    pages.write(idx, &book)
}

#[derive(Clone, Copy, Default)]
struct Row {
    q: i128,
    cash: u64,
    value: i128,
    open: i128,
    health: i128,
}

fn atoms(x: i128) -> Result<i128> {
    require!(x % SCALE == 0, Fault::Amount);
    Ok(x / SCALE)
}

#[inline(never)]
fn value(ip: &Isolated, s: Snapshot) -> Result<Row> {
    require!(
        ip.core.market == ID16
            && ip.sub_id == 0
            && ip.fraction() == 0
            && !ip.core.has_orders()
            && ip.core.reservations == 0
            && ip.closed == 0,
        Fault::Obligation
    );
    let p = ip.core.financial()?;
    let units = ip.funded_units()?;
    let h = portfolio_funded(units, 0, &[(ID16, p, s)]).map_err(|_| Fault::Arithmetic)?;
    let open = p.open(s.price).map_err(|_| Fault::Arithmetic)?;
    Ok(Row {
        q: p.q,
        cash: ip.cash,
        value: atoms(h.equity - units)?,
        open,
        health: h.surplus_bps,
    })
}

fn peer(
    pages: &mut Accounts,
    layout: &RiskLayout,
    id: Address,
) -> Result<(usize, ExecutionRecord, usize, Isolated)> {
    let r = pages.lookup(
        key(&[b"exec", id.as_ref()]),
        true,
        Fault::IncompletePortfolio,
    )?;
    let record: ExecutionRecord = pages.read(r)?;
    require!(
        record.version == VERSION && record.financial == id,
        Fault::StaleMembership
    );
    let j = pages.lookup(id, true, Fault::IncompletePortfolio)?;
    let ip: Isolated = pages.read(j)?;
    require!(
        ip.version == VERSION
            && key(&[
                b"iso",
                ip.margin.as_ref(),
                &ID16.to_le_bytes(),
                &0u16.to_le_bytes()
            ]) == id,
        Fault::StaleMembership
    );
    old_membership(pages, layout, &record, &ip)?;
    Ok((r, record, j, ip))
}

#[inline(never)]
fn census(a: &ExecuteAdlPair, pages: &mut Accounts, s: Snapshot) -> Result<Vec<Row>> {
    let b = &a.settlement;
    let mut out = Vec::with_capacity(N);
    let mut net = 0;
    let mut total = 0;
    let mut accounts = Vec::with_capacity(N);
    let mut receiver = false;
    for (i, id) in b.participants.iter().copied().enumerate() {
        if id == Address::default() {
            break;
        }
        let (m, owner, x) = if id == a.record.financial {
            (*a.margin.address(), a.margin.owner, value(&a.position, s)?)
        } else if id == a.opposite_record.financial {
            (
                *a.opposite.address(),
                a.opposite.owner,
                value(&a.opposite_position, s)?,
            )
        } else {
            let (_, _, _, ip) = peer(pages, &a.layout, id)?;
            let at = pages.witness(ip.margin, Fault::IncompletePortfolio)?;
            let root: Margin = pages.read(at)?;
            require!(
                root.domain == b.domain
                    && root.mode == 0
                    && root.kind == b.kinds[i]
                    && root.version == VERSION
                    && root.closed == 0,
                Fault::Mode
            );
            (ip.margin, root.owner, value(&ip, s)?)
        };
        require!(
            !accounts.contains(&owner) && (x.q == 0) == (b.opened[i] == 0),
            Fault::Alias
        );
        accounts.push(owner);
        if b.kinds[i] == 1 {
            require!(x.q == 0 && x.value == 0, Fault::Mode);
        }
        if b.kinds[i] == backstop::BACKSTOP {
            require!(
                !receiver && Some(m) == a.authorization.named_backstop,
                Fault::MakerBinding
            );
            receiver = true;
        }
        net += x.q;
        total += x.value;
        out.push(x);
    }
    require!(
        receiver
            && net == 0
            && total >= 0
            && b.pool_subatoms == (total * SCALE) as u128
            && b.dust_subatoms == 0,
        Fault::Backing
    );
    Ok(out)
}

#[inline(never)]
fn update(
    pages: &mut Accounts,
    layout: &RiskLayout,
    record: &mut ExecutionRecord,
    ip: &mut Isolated,
    s: Snapshot,
    q: i128,
    cash: u64,
) -> Result<()> {
    let p = Position {
        q,
        basis: q * s.price,
        checkpoint: q * s.index,
        ..Position::default()
    };
    let h = portfolio_funded(i128::from(cash) * SCALE, 0, &[(ID16, p, s)])
        .map_err(|_| Fault::Arithmetic)?;
    require!(q == 0 || h.surplus_bps > 0, Fault::Capacity);
    let change = Movement::plan(pages, layout, record, ip, p, cash)?;
    let loc = apply_movements(pages, layout, &[(0, change)])?;
    record.set_location(loc[0]);
    ip.cash = cash;
    ip.core.apply(p)?;
    advance(&mut record.sequence)?;
    advance(&mut record.order_nonce)
}

#[inline(never)]
fn update_peer(
    pages: &mut Accounts,
    layout: &RiskLayout,
    id: Address,
    s: Snapshot,
    q: i128,
    cash: u64,
) -> Result<()> {
    let (r, mut rec, j, mut ip) = peer(pages, layout, id)?;
    update(pages, layout, &mut rec, &mut ip, s, q, cash)?;
    pages.write(r, &rec)?;
    pages.write(j, &ip)
}

#[inline(never)]
fn exhausted(a: &ExecuteAdlPair, pages: &mut Accounts, s: Snapshot, now: i64) -> Result<()> {
    let prior = InsuranceBalances {
        market: ID16,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: a.journal.funding_epoch,
            limit_atoms: a.journal.limit_atoms.into(),
            drawn_atoms: a.journal.gross_drawn.into(),
        },
        insurance_tokens: a.insurance_vault.amount().into(),
        insurance_funded: a.insurance.funded.into(),
        custody_tokens: a.vault.amount().into(),
        available_units: a
            .settlement
            .pool_subatoms
            .try_into()
            .map_err(|_| Fault::Backing)?,
        refund_units: a
            .journal
            .refund_units
            .try_into()
            .map_err(|_| Fault::Backing)?,
    };
    let named = a.authorization.named_backstop.ok_or(Fault::MakerBinding)?;
    if named == *a.opposite.address() {
        // The signed commitment permits netting at this price. Use the existing
        // admission calculation even though ordinary insurance cannot settle the loss.
        let j = pages.witness(
            key(&[b"backstop_cap", named.as_ref(), &ID16.to_le_bytes()]),
            Fault::MakerBinding,
        )?;
        let cap: BackstopCapacity = pages.read(j)?;
        require!(
            a.opposite.kind == backstop::BACKSTOP && cap.notice()?.accepts_new_takeover(now),
            Fault::BackstopNotice
        );
        let ip = &a.opposite_position;
        let post = rivalt_v03_core::takeover::Receiver {
            position: ip.core.financial()?,
            committed_cash: ip.cash.into(),
            reserved_cash: ip.core.reservations.into(),
            max_base: cap.max_abs_base.into(),
            reserved_base: cap.reserved_base.into(),
            stress_atoms: cap.stress_atoms.into(),
        }
        .accept(ID16, s, a.position.core.q.into(), ip.fraction().into())
        .map_err(|_| Fault::Capacity)?;
        require!(post.q == 0, Fault::Capacity);
    } else {
        require!(
            !adl::ordinary_receiver_available(a, pages, s, now, named)?,
            Fault::OrdinaryTakeoverAvailable
        );
    }
    let drawable = prior
        .drawable_atoms(a.risk.funding_epoch)
        .map_err(|_| Fault::Backing)?;
    // A receiver can take lots but cannot fund an uncovered loss. Refuse even partial unused insurance.
    require!(drawable == 0, Fault::OrdinaryTakeoverAvailable);
    Ok(())
}

#[inline(never)]
pub(super) fn cut(
    a: &mut ExecuteAdlPair,
    pages: &mut Accounts,
    s: Snapshot,
    now: i64,
) -> Result<()> {
    require!(
        a.market.id == ID16
            && a.risk.cross_holds == 0
            && a.risk.isolated_default
            && a.evidence.record_sequence == a.record.sequence
            && a.evidence.price == s.price
            && a.evidence.funding_index == s.index
            && a.evidence.funding_epoch == a.risk.funding_epoch
            && a.evidence.source_sequence == a.risk.source_sequence,
        Fault::DefaultEpoch
    );
    let rows = census(a, pages, s)?;
    exhausted(a, pages, s, now)?;
    let find = |id: Address| {
        a.settlement
            .participants
            .iter()
            .position(|x| *x == id)
            .ok_or(Fault::IncompletePortfolio)
    };
    let d = find(a.record.financial)?;
    let o = find(a.opposite_record.financial)?;
    let debt = rows[d];
    let loss = -debt.value - i128::from(debt.cash);
    require!(
        a.margin.kind == 0
            && matches!(a.opposite.kind, 0 | backstop::BACKSTOP)
            && debt.q.abs() == 1
            && loss > 0
            && loss * SCALE == a.evidence.deficit,
        Fault::NoVerifiedDeficit
    );
    let first = rows
        .iter()
        .enumerate()
        .filter(|(i, x)| {
            a.settlement.kinds[*i] == 0 && x.q == -debt.q && x.health > 0 && x.open >= 0
        })
        .min_by_key(|(i, _)| a.settlement.opened[*i])
        .map(|(i, _)| i);
    if a.opposite.kind == 0 {
        require!(first == Some(o), Fault::IneligibleAdlPair);
    } else {
        require!(rows[o].q == -debt.q && rows[o].health > 0, Fault::Capacity);
    }
    let face = rows.iter().map(|x| x.value.max(0)).sum::<i128>();
    let budget = face - loss;
    require!(
        face > 0 && budget >= 0 && face <= i128::from(MAX_ATOMS),
        Fault::Backing
    );
    let mut collected = 0u64;
    let mut issued = 0u64;
    for (i, x) in rows.iter().enumerate() {
        let debit = u64::try_from((-x.value).max(0).min(i128::from(x.cash)))
            .map_err(|_| Fault::Arithmetic)?;
        require!(i == d || i128::from(x.cash) + x.value >= 0, Fault::Capacity);
        let gain = x.value.max(0);
        let award = u64::try_from(gain * budget / face).map_err(|_| Fault::Arithmetic)?;
        a.settlement.receipts[i] = a.settlement.receipts[i]
            .checked_add(award)
            .ok_or(Fault::Arithmetic)?;
        collected = collected.checked_add(debit).ok_or(Fault::Arithmetic)?;
        issued = issued.checked_add(award).ok_or(Fault::Arithmetic)?;
        let cash = x.cash - debit;
        if i == d || i == o {
            a.settlement.opened[i] = 0;
        } else if x.q != 0 || x.value != 0 {
            update_peer(pages, &a.layout, a.settlement.participants[i], s, x.q, cash)?;
        }
    }
    update(pages, &a.layout, &mut a.record, &mut a.position, s, 0, 0)?;
    update(
        pages,
        &a.layout,
        &mut a.opposite_record,
        &mut a.opposite_position,
        s,
        0,
        rows[o].cash,
    )?;
    pages.finish()?;
    require!(
        rows[o].value >= 0
            && i128::from(collected) * SCALE + a.settlement.pool_subatoms as i128 == budget * SCALE,
        Fault::Backing
    );
    let allocated = a.ledger.allocated()?;
    a.ledger.active_atoms = a
        .ledger
        .active_atoms
        .checked_sub(collected)
        .ok_or(Fault::Backing)?;
    a.ledger.settlement_atoms = a
        .ledger
        .settlement_atoms
        .checked_add(collected)
        .ok_or(Fault::Backing)?;
    require!(
        a.ledger.allocated()? == allocated && allocated <= a.vault.amount(),
        Fault::Backing
    );
    let dust = budget - i128::from(issued);
    a.settlement.pool_subatoms = 0;
    a.settlement.dust_subatoms = u128::try_from(dust * SCALE).map_err(|_| Fault::Backing)?;
    a.settlement.losses = a
        .settlement
        .losses
        .checked_add(loss as u64)
        .ok_or(Fault::Arithmetic)?;
    a.settlement.impairments = a
        .settlement
        .impairments
        .checked_add((face - i128::from(issued)) as u64)
        .ok_or(Fault::Arithmetic)?;
    require!(face - i128::from(issued) - loss == dust, Fault::Backing);
    advance(&mut a.settlement.sequence)?;
    advance(&mut a.margin.sequence)?;
    advance(&mut a.opposite.sequence)?;
    advance(&mut a.ledger.sequence)?;
    a.authorization.used = 1;
    a.risk.settlement_status = 0;
    a.risk.isolated_default = false;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)
}
