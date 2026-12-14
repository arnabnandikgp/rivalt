//! Replace an ended maker commitment atomically with a fresh venue enrollment.
//! Old owner PDAs and their historical recovery scopes never change.
use super::*;
use pinocchio::sysvars::instructions::Instructions;

#[inline(never)]
pub fn rotate(
    id: &Address,
    s: &mut State,
    b: &mut Book,
    config: &AccountView,
    operator: &AccountView,
    old_owner: &AccountView,
    rest: &mut [AccountView],
    seeds: &[Seed],
    registry: u32,
) -> Result<()> {
    if rest.len() != 12
        || operator.address().to_bytes() != s.operator
        || s.successor != [0; 32]
        || registry == s.registry
        || b.queued()? != 0
        || b.supply()? == 0
        || s.idle == 0
    {
        return Err(BAD);
    }
    let (finance, other) = rest.split_at_mut(6);
    let [next, owner, old_wallet, wallet, target, sysvar] = other else {
        return Err(BAD);
    };
    let current = sheet::read(s, old_owner.address(), finance)?;
    let parked = s.legacy_shares.iter().any(|w| *w != 0);
    if current.root_cash != 0
        || current.lane_cash != 0
        || current.q != 0
        || current.lane_active == 1
        || (!parked && (!current.clean || current.funded != i128::from(s.idle) * sheet::UNIT))
    {
        return Err(BAD);
    }
    blank(next, id, POOL_BYTES)?;
    if old_wallet.address().to_bytes() != s.wallet
        || owner.address().to_bytes() != derive(id, &[b"pl-owner", next.address().as_ref()])
        || next.address() == config.address()
    {
        return Err(BAD);
    }
    token::amount(old_wallet, &s.mint, old_owner.address(), true)?;
    token::amount(wallet, &s.mint, owner.address(), true)?;
    let sys = Instructions::try_from(&*sysvar)?;
    let current_ix = sys.get_instruction_relative(0)?;
    let approve = sys.get_instruction_relative(1)?;
    if current_ix.get_program_id() != id
        || current_ix.get_instruction_account_at(1)?.key != *config.address()
        || approve.get_program_id() != id
        || approve.get_instruction_account_at(1)?.key != *next.address()
    {
        return Err(BAD);
    }
    let bytes = approve.get_instruction_data();
    if sheet::field::<8>(bytes, 0)? != 1u64.to_le_bytes() {
        return Err(BAD);
    }
    match Action::try_from_slice(&bytes[8..]).map_err(|_| BAD)? {
        Action::Maker { data }
            if sheet::field::<8>(&data, 0)? == sheet::REGISTER_MAKER
                && sheet::field::<4>(&data, 8)? == registry.to_le_bytes() => {}
        _ => return Err(BAD),
    }
    let mut n = Box::new(s.clone());
    n.seq = 1;
    n.registry = registry;
    n.wallet = wallet.address().to_bytes();
    n.members = b.0;
    n.legacy_owners = [[0; 32]; MEMBERS];
    n.legacy_shares = [0; MEMBERS];
    n.recovered = 0;
    n.winding = false;
    n.paused_slot = 0;
    n.loaned_signer = false;
    let zero = 0u16.to_le_bytes();
    let mid = n.mid.to_le_bytes();
    let reg = registry.to_le_bytes();
    n.sheet[0] = derive(&CLEARING, &[b"margin", owner.address().as_ref(), &reg]);
    n.sheet[1] = derive(&CLEARING, &[b"iso", &n.sheet[0], &mid, &zero]);
    n.sheet[2] = derive(&CLEARING, &[b"maker_cap", &reg, &mid, &zero]);
    n.sheet[3] = derive(
        &CLEARING,
        &[
            b"trader_residual",
            &n.domain,
            owner.address().as_ref(),
            &zero,
        ],
    );
    token::transfer(
        old_wallet,
        wallet,
        old_owner,
        target,
        s.idle.checked_add(b.pending()?).ok_or(BAD)?,
        Some(seeds),
    )?;
    write(next, &*n)?;
    s.idle = 0;
    s.successor = next.address().to_bytes();
    s.closed = !parked;
    b.0 = [Member::default(); MEMBERS];
    Ok(())
}
