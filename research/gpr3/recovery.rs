//! Only compiled inside the generated fresh-bank overlay. Single-seal exact-atom subset.
use super::insurance::InsuranceAccounts;
use super::*;
use anchor_spl::token::TokenAccount;
use rivalt_v03_core::{
    default::MarketPolicy,
    takeover::{ClosureAllocation, TakeoverValue},
    SCALE,
};

pub(super) fn enabled(id: u32) -> bool {
    matches!(id, 14 | 15)
}

use super::statistics::{delta, exact, gcd};

pub(super) fn cross(counter: &mut FeeCounter, before: Position, after: Position) -> Result<()> {
    // Cross assets can change liability priority. Even flat credits stay in review.
    counter.review_delta = counter
        .review_delta
        .checked_add(delta(
            before != Position::default(),
            after != Position::default(),
        ))
        .ok_or(Fault::Arithmetic)?;
    Ok(())
}

// The unsigned membership indicator is local. Only the sum of the signed stripes
// is a count. A route can leave through a different stripe than the one it entered.
pub(super) fn class(p: Position) -> (i64, i128) {
    if p.q == 0 && p.basis == 0 && p.checkpoint == 0 && p.funding == 0 && p.trading >= 0 {
        (0, p.trading)
    } else {
        (1, 0)
    }
}

pub(super) fn post(
    counter: &mut FeeCounter,
    risk: &MarketRiskEntry,
    source: &mut Isolated,
    next: Position,
) -> Result<()> {
    let (before, old) = class(source.core.financial()?);
    let (after, new) = class(next);
    if risk.default_epoch > 1 || (risk.default_epoch == 1 && risk.settlement_status == 0) {
        // An unconverted award cannot be traded through or used as collateral.
        require!(!source.historical, Fault::DefaultRestricted);
        return Ok(());
    }
    require!(source.historical == (old > 0), Fault::Backing);
    counter.review_delta = counter
        .review_delta
        .checked_add(delta(before != 0, after != 0))
        .ok_or(Fault::Arithmetic)?;
    counter.flat_delta = counter
        .flat_delta
        .checked_add(new - old)
        .ok_or(Fault::Arithmetic)?;
    // Includes old claims since removed. This can only make divisibility stricter.
    counter.quantum = gcd(counter.quantum, new);
    source.historical = new > 0;
    Ok(())
}

#[inline(never)]
fn audit(
    a: &TakePositions,
    accounts: &mut Accounts,
    shard: &SettlementShard,
) -> Result<(i128, i128)> {
    let market = *a.market.address();
    let mut count = shard.review_offset;
    let mut pending = 0u128;
    let mut face = -shard.paid_before;
    let mut quantum = 0i128;
    let fees = key(&[b"fee", &a.market.id.to_le_bytes(), &0u16.to_le_bytes()]);
    let index = accounts.witness(fees, Fault::Backing)?;
    let lane: FeeLane = accounts.read(index)?;
    require!(
        lane.market == market
            && lane.version == VERSION
            && lane.shard == 0
            && lane.insurance_atoms == 0,
        Fault::Backing
    );
    for i in 0..FEE_COUNTER_COUNT {
        let k = key(&[b"fee_counter", market.as_ref(), &[i]]);
        let index = accounts.witness(k, Fault::Backing)?;
        let stripe: FeeCounter = accounts.read(index)?;
        require!(
            stripe.version == VERSION
                && stripe.market == market
                && stripe.shard == i
                && stripe.pending_fills <= stripe.pending_atoms,
            Fault::Backing
        );
        pending += u128::from(stripe.pending_atoms);
        count = count
            .checked_add(stripe.review_delta)
            .ok_or(Fault::Arithmetic)?;
        face = face
            .checked_add(stripe.flat_delta)
            .ok_or(Fault::Arithmetic)?;
        quantum = gcd(quantum, stripe.quantum);
    }
    // The release sweep requires a nonzero whole entitlement. A pending
    // fee below that threshold cannot make the book impossible to resolve.
    require!(
        pending + u128::from(lane.insurance_carry) < 4,
        Fault::Backing
    );
    require!(
        !shard.ineligible && count >= 2 && face > 0 && quantum > 0,
        Fault::Obligation
    );
    // The source was revalued by the takeover planner. Prove each other live
    // non-skippable row once. No raw member of an old generation is admissible.
    let mut net = i128::from(a.position.core.q);
    let mut seen = 1i64;
    for i in 0..accounts.views.len() {
        let view = &accounts.views[i];
        if view.owner() != &ID || view.data_len() < 8 {
            continue;
        }
        let disc: [u8; 8] = view.try_borrow()?[..8]
            .try_into()
            .map_err(|_| Fault::Version)?;
        let address = *view.address();
        let p = if disc == *ExecutionRecord::DISCRIMINATOR {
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
            ip.core.financial()?
        } else if disc == *Margin::DISCRIMINATOR {
            let j = accounts.witness(address, Fault::Backing)?;
            let m: Margin = accounts.read(j)?;
            require!(
                m.version == VERSION
                    && m.mode == 1
                    && m.closed == 0
                    && m.active_session() == 0
                    && m.domain == *a.domain.address()
                    && address == key(&[b"margin", m.owner.as_ref(), &m.id.to_le_bytes()]),
                Fault::IncompletePortfolio
            );
            m.slots
                .iter()
                .find(|row| row.market == a.market.id)
                .ok_or(Fault::IncompletePortfolio)?
                .financial()?
        } else {
            continue;
        };
        let price = a
            .risk
            .price
            .checked_mul(rivalt_v03_core::PRICE_QUANTUM)
            .ok_or(Fault::Arithmetic)?;
        require!(
            p.q != 0
                && p.q.checked_mul(price) == Some(p.basis)
                && p.trading == 0
                && p.funding == 0
                && p.q.checked_mul(a.risk.funding_index) == Some(p.checkpoint),
            Fault::IneligibleAdlPair
        );
        net = net.checked_add(p.q).ok_or(Fault::Arithmetic)?;
        seen += 1;
    }
    require!(seen == count && net == 0, Fault::Obligation);
    Ok((face, quantum))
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
) -> Result<(ClosureAllocation, i128, u64)> {
    require!(
        a.risk.default_epoch == 1
            && a.risk.settlement_status == 1
            && a.risk.has_isolated_default()
            && a.risk.cross_holds == 0
            && a.risk.funding_epoch == 0
            && shard.face == 0
            && shard.pool_subatoms == 0
            && shard.dust_subatoms == 0
            && value.equity < 0
            && a.receiver_position.core.clear()
            && carry == 0,
        Fault::DefaultEpoch
    );
    let (face, quantum) = audit(a, accounts, shard)?;
    let mut plan = value
        .allocate(policy, 0, carry)
        .map_err(|_| Fault::Arithmetic)?;
    let debt = plan.required_insurance_units;
    require!(
        debt == -value.equity
            && plan.trader_flat.trading == -debt
            && plan.trader_flat.funding == 0
            && plan.pool_units.checked_add(debt) == Some(face),
        Fault::Backing
    );
    let before = fund.balances(a.market.id, ledger_shard, vault, 0)?;
    let atoms = before
        .drawable_atoms(a.risk.funding_epoch)
        .map_err(|_| Fault::InsuranceLimit)?;
    let insured = atoms.checked_mul(SCALE).ok_or(Fault::Arithmetic)?;
    // Never use a fee forecast. Require actual partial insurance in this experiment.
    require!(
        insured > 0 && insured < debt && before.refund_units == 0,
        Fault::InsuranceLimit
    );
    let award = plan
        .pool_units
        .checked_add(insured)
        .ok_or(Fault::Arithmetic)?;
    let g = gcd(face, award);
    let divisor = (face / g).checked_mul(SCALE).ok_or(Fault::Arithmetic)?;
    require!(quantum % divisor == 0, Fault::Obligation);
    let (_, drawn, _) = before
        .reserve(insured, a.risk.funding_epoch)
        .map_err(|_| Fault::InsuranceLimit)?;
    let movement = fund.transfer(&a.domain, vault, before, drawn, drawn, insured)?;
    require!(
        i128::from(movement.draw) == atoms && movement.refund == 0,
        Fault::Backing
    );
    // The partial draw covers exactly its own part of the debt. The remainder
    // is retired against the historical impairment, never journaled as insurance.
    let uncovered = debt.checked_sub(insured).ok_or(Fault::Backing)?;
    require!(face.checked_sub(award) == Some(uncovered), Fault::Backing);
    shard.face = face;
    shard.award = award;
    shard.remaining = award;
    shard.outstanding = face;
    shard.extinguished = uncovered;
    plan.trader_flat = Position::default();
    plan.pool_units = award;
    plan.required_insurance_units = 0;
    a.risk.isolated_default = false;
    a.risk.settlement_status = 0;
    advance(&mut a.risk.risk_policy_version)?;
    advance(&mut a.risk.sequence)?;
    Ok((plan, insured, movement.draw))
}

pub(super) fn convert(
    accounts: &mut Accounts,
    c: &ManageClaim,
    ip: &mut Isolated,
    requested: u64,
) -> Result<()> {
    let (index, mut shard) = withdrawal::settlement_shard(accounts, c.ledger.domain, c.market.id)?;
    let (check, raw) = class(ip.core.financial()?);
    require!(
        check == 0 && raw > 0 && shard.face > 0 && shard.award > 0 && raw <= shard.outstanding,
        Fault::Backing
    );
    let net = exact(shard.face, shard.award, raw).ok_or(Fault::Backing)?;
    require!(
        net > 0 && net % SCALE == 0 && net <= shard.remaining,
        Fault::Backing
    );
    // A partial payout would leave the rest of the reserved award available
    // to later ordinary creditors in this one-step conversion experiment.
    require!(i128::from(requested) * SCALE >= net, Fault::Obligation);
    shard.outstanding -= raw;
    shard.remaining -= net;
    require!(
        (shard.outstanding == 0) == (shard.remaining == 0),
        Fault::Backing
    );
    shard.pool_subatoms = shard
        .pool_subatoms
        .checked_add(net as u128)
        .ok_or(Fault::Backing)?;
    accounts.write(index, &shard)?;
    ip.core.trading = net;
    ip.historical = false;
    Ok(())
}
