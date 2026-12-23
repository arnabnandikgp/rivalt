// Appended inside the disposable recovery module. The only eligible case is
// the recorded second wave. Never overwrite its original observation.
#[inline(never)]
pub(super) fn advance_wave(
    accounts: &mut Accounts,
    domain: Address,
    risk: &MarketRiskEntry,
    step: u8,
    source: Option<(Address, u64)>,
    receiver: Address,
    members: u32,
    lots: i128,
    amount: i128,
) -> Result<()> {
    require!(
        risk.settlement_status == 1
            && risk.default_epoch == 2
            && risk.cross_holds == 0
            && risk.has_isolated_default()
            && enabled(risk.market_id),
        Fault::DefaultRestricted
    );
    let (idx, mut case) = case(accounts, domain, risk.market_id, 2)?;
    require!(
        case.policy_revision == risk.risk_policy_version
            && case.progress_step == step
            && case.group_members > 0
            && case.group_lots > 0
            && case.q > 0
            && step < 3
            && lots > 0
            && amount > 0
            && members > 0,
        Fault::DefaultEpoch
    );
    if step == 0 {
        require!(case.position != receiver, Fault::Alias);
        case.wave_receiver = receiver;
    }
    require!(case.wave_receiver == receiver, Fault::DefaultEpoch);
    if let Some((position, generation)) = source {
        require!(
            step == 2
                && case.position == position
                && case.generation == generation
                && case.finished_members == u64::from(case.group_members)
                && case.finished_lots == case.group_lots
                && lots == i128::from(case.q),
            Fault::DefaultEvidenceRequired
        );
    } else {
        require!(step < 2, Fault::DefaultEpoch);
    }
    case.finished_members = case
        .finished_members
        .checked_add(u64::from(members))
        .ok_or(Fault::Arithmetic)?;
    case.finished_lots = case
        .finished_lots
        .checked_add(lots)
        .ok_or(Fault::Arithmetic)?;
    case.resources = case
        .resources
        .checked_add(amount)
        .ok_or(Fault::Arithmetic)?;
    case.progress_step += 1;
    accounts.write(idx, &case)
}
