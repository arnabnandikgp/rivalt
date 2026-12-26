//! Private, fresh-market settlement. The beneficiary is loaded through the
//! normal signed claim path, never from a keeper-provided claim or scan.
use super::*;
use anchor_spl::token::{Token, TokenAccount};
use rivalt_v03_core::{
    default::{MarketPolicy, SettlementStatus},
    obligations::{
        live::Register,
        payment::{plan_current, Backing, Claim, Payment},
        scan::Scope,
        Layout, SlotState,
    },
};

#[inline(never)]
pub(super) fn registers(a: &mut Accounts, layout: Layout) -> Result<Vec<Register>> {
    require!(
        layout.shards.is_power_of_two() && layout.shards <= 32,
        Fault::RiskLayout
    );
    let mut rows = Vec::with_capacity(layout.shards.into());
    for shard in 0..layout.shards {
        let address = key(&[
            b"recovery_shadow",
            &layout.market.to_le_bytes(),
            &shard.to_le_bytes(),
        ]);
        let index = a.witness(address, Fault::IncompletePortfolio)?;
        let view = &a.views[index];
        require!(view.owner() == &ID && !view.executable(), Fault::Version);
        let row =
            Register::decode(layout, shard, &view.try_borrow()?).map_err(|_| Fault::Version)?;
        require!(row.directory().incarnation == 1, Fault::Version);
        rows.push(row);
    }
    Ok(rows)
}

// Classic SPL Token only, with the same fixed mint, PDA and authority as custody.
#[inline(never)]
pub(super) fn custody(a: &mut Accounts, domain: &Domain) -> Result<u64> {
    let d = domain.id.to_le_bytes();
    let s = 0u16.to_le_bytes();
    let vault = key(&[b"vault", &d, &s, domain.mint.as_ref()]);
    require!(vault == domain.vault, Fault::Backing);
    let i = a.witness(vault, Fault::Backing)?;
    let view = &a.views[i];
    require!(
        view.owner() == &Token::id() && !view.executable(),
        Fault::Backing
    );
    let bytes = view.try_borrow()?;
    require!(
        bytes.len() == TokenAccount::LEN
            && &bytes[..32] == domain.mint.as_ref()
            && &bytes[32..64] == key(&[b"vault_auth", &d, &s]).as_ref()
            && bytes[108] == 1,
        Fault::Backing
    );
    Ok(u64::from_le_bytes(
        bytes[64..72].try_into().map_err(|_| Fault::Backing)?,
    ))
}

#[inline(never)]
pub(super) fn evidence(
    a: &mut Accounts,
    domain: Address,
    market: u32,
    risk: &MarketRiskEntry,
) -> Result<()> {
    require!(
        matches!(risk.settlement_status, 1 | 2) && risk.isolated_default && risk.cross_holds == 0,
        Fault::DefaultRestricted
    );
    let mid = market.to_le_bytes();
    let id = key(&[
        b"default_case",
        domain.as_ref(),
        &mid,
        &risk.default_epoch.to_le_bytes(),
    ]);
    let i = a.witness(id, Fault::DefaultRestricted)?;
    let case: DefaultCase = a.read(i)?;
    require!(
        case.version == VERSION
            && case.domain == domain
            && case.market == market
            && case.epoch == risk.default_epoch
            && risk.accepts_evidence_revision(case.policy_revision)
            && case.deficit > 0,
        Fault::DefaultEpoch
    );
    let i = a.witness(case.position, Fault::IncompletePortfolio)?;
    let source: Isolated = a.read(i)?;
    require!(
        case.position
            == key(&[
                b"iso",
                source.margin.as_ref(),
                &mid,
                &source.sub_id.to_le_bytes()
            ])
            && source.version == VERSION
            && source.core.market == market
            && source.core.generation >= case.generation
            && source.core.clear()
            && source.fraction() == 0,
        Fault::Obligation
    );
    Ok(())
}

#[inline(never)]
pub(super) fn payment(
    a: &mut Accounts,
    c: &ManageClaim,
    ip: &Isolated,
    snapshot: Snapshot,
    requested: u64,
    minimum: u64,
) -> Result<Payment> {
    let domain = *c.domain.address();
    let market = c.market.id;
    let mid = market.to_le_bytes();
    require!(
        c.market.cross_eligible == 0
            && c.margin.mode == 0
            && c.margin.active_session() == 0
            && c.record.indexed == 0
            && c.record.market == market
            && c.record.cross == 0,
        Fault::DefaultRestricted
    );
    evidence(a, domain, market, &c.risk)?;
    let journal = key(&[b"ins_journal", domain.as_ref(), &mid, &0u16.to_le_bytes()]);
    let idx = a.witness(journal, Fault::IncompletePortfolio)?;
    let j: InsuranceJournal = a.read(idx)?;
    require!(
        j.version == VERSION
            && j.domain == domain
            && j.market == *c.market.address()
            && j.insurance == key(&[b"ins", &mid])
            && j.shard == 0,
        Fault::Backing
    );
    let (_, pool) = withdrawal::settlement_shard(a, domain, market)?;
    let layout = Layout {
        market,
        shards: c.layout.shards,
    };
    let rows = registers(a, layout)?;
    let record =
        recovery::project(layout, c.record.financial, &ip.core, ip.fraction(), false)?.record();
    require!(record.shard == c.record.shard, Fault::StaleMembership);
    let scope = Scope {
        layout,
        epoch: c.risk.default_epoch,
        policy: c.risk.risk_policy_version,
    };
    let backing = Backing {
        policy: MarketPolicy {
            market,
            // The core preserves the current revision for either kind of isolated hold.
            status: SettlementStatus::Pending,
            epoch: scope.epoch,
            revision: scope.policy,
        },
        isolated_default: c.risk.isolated_default,
        cross_holds: c.risk.cross_holds,
        pool_units: pool.pool_subatoms,
        dust_units: pool.dust_subatoms,
        insurance_refund_units: j.refund_units,
        // One canonical isolated case per epoch. Its source is clear above.
        unfinished_cases: 0,
        vault_atoms: custody(a, &c.domain)?,
        active_atoms: c.ledger.active_atoms,
        posted_fee_atoms: c.ledger.fee_atoms,
        settlement_atoms: c.ledger.settlement_atoms,
        // Conservative scope. Any additional settlement allocation refuses
        // this path until it has its own authenticated reconciliation.
        other_settlement_units: 0,
    };
    let claim = Claim {
        record,
        state: SlotState {
            position: ip.core.financial()?,
            funded_fraction: ip.fraction().into(),
            reserved_atoms: ip.core.reservations.into(),
            orders: ip.core.order_count(),
            cross: false,
        },
        cash: ip.cash,
        requested,
        minimum,
    };
    plan_current(scope, backing, &rows, snapshot, claim).map_err(|_| Fault::Obligation.into())
}
