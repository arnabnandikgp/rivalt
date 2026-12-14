//! A pool can sign only the enumerated maker operations on its single registration.
//! Unwind grants one ephemeral flag-8 delegate across three adjacent top-level instructions.
use super::*;
use pinocchio::{
    cpi::{invoke_signed_with_bounds, Signer},
    instruction::{InstructionAccount, InstructionView},
    sysvars::instructions::Instructions,
};
use sheet::*;

fn invoke(
    target: &AccountView,
    inner: &[AccountView],
    flags: &[(bool, bool)],
    allowed_owner: &Address,
    data: &[u8],
    seeds: &[Seed],
) -> Result<()> {
    if !target.executable() || inner.len() != flags.len() {
        return Err(BAD);
    }
    let metas = flags
        .iter()
        .zip(inner)
        .map(|(&(w, sign), a)| {
            if sign && a.address() != allowed_owner && !a.is_signer() {
                return Err(BAD);
            }
            Ok(InstructionAccount::new(a.address(), w, sign))
        })
        .collect::<Result<Vec<_>>>()?;
    invoke_signed_with_bounds::<24, _>(
        &InstructionView {
            program_id: target.address(),
            accounts: &metas,
            data,
        },
        inner,
        &[Signer::from(seeds)],
    )
}

pub(super) fn shortfall(s: &State, book: &Book, v: &Sheet) -> Result<bool> {
    let supply = book.supply()?;
    if supply == 0 {
        return Ok(false);
    }
    let queued = book.queued()?;
    let face = v.funded.checked_add(v.claims).ok_or(BAD)?;
    Ok(queued > 0
        && (face <= 0
            // Both the open and the clean checkpoint require whole-atom NAV.
            || face % UNIT != 0
            || v.irredeemable
            || (!v.clean && !v.safe_open_exit)
            || i128::from(s.idle) * UNIT * i128::from(supply)
                < face.checked_mul(i128::from(queued)).ok_or(BAD)?))
}
pub fn operate(
    pool_program: &Address,
    s: &mut State,
    b: &Book,
    actor: &AccountView,
    auth: &AccountView,
    rest: &[AccountView],
    seeds: &[Seed],
    data: &[u8],
) -> Result<()> {
    if rest.len() < 7 || data.len() < 8 {
        return Err(BAD);
    }
    let (finance, other) = rest.split_at(6);
    let (target, inner) = other.split_first().ok_or(BAD)?;
    let v = sheet::read(s, auth.address(), finance)?;
    let op = field::<8>(data, 0)?;
    let n = || Ok::<_, pinocchio::error::ProgramError>(u64::from_le_bytes(field(data, 8)?));
    let check = |i: usize, key: Key| -> Result<()> {
        if inner.get(i).is_some_and(|a| a.address().to_bytes() == key) {
            Ok(())
        } else {
            Err(BAD)
        }
    };
    let id = s.registry.to_le_bytes();
    let reg = derive(&CLEARING, &[b"maker", &id]);
    let operator = actor.address().to_bytes() == s.operator;
    let start =
        operator && !s.winding && s.legacy_shares.iter().all(|w| *w == 0) && b.queued()? == 0;
    let exit = operator
        || s.winding
        || s.legacy_shares.iter().any(|w| *w > 0)
        || (b.eligible(Clock::get()?.slot)? && shortfall(s, b, &v)?);
    let owner = auth.address().to_bytes();
    if op != CREATE_BOOK && target.address() != &CLEARING {
        return Err(BAD);
    }
    let invoke_with_witnesses = |fixed: &[(bool, bool)]| {
        let extra = inner.get(fixed.len()..).ok_or(BAD)?;
        let mut flags = fixed.to_vec();
        flags.extend(extra.iter().map(|a| (a.is_writable(), false)));
        invoke(target, inner, &flags, auth.address(), data, seeds)
    };
    let flags = match op {
        REGISTER_MAKER if start && field::<4>(data, 8)? == id => {
            check(1, owner)?;
            check(3, s.domain)?;
            check(4, s.sheet[0])?;
            check(5, reg)?;
            check(6, s.producer)?;
            REGISTER_MAKER_FLAGS
        }
        CREATE_BOOK
            if start
                && target.address().to_bytes() == s.producer
                && matches!(data.len(), n if n>151)
                && field::<32>(data, 8)? == s.sheet[1]
                && field::<32>(data, 40)? == s.domain
                && field::<32>(data, 72)? == s.market
                && field::<4>(data, 104)? == s.registry.to_le_bytes()
                && field::<2>(data, 109)? == s.quote_ttl.to_le_bytes()
                && field::<32>(data, data.len() - 40)?
                    == derive(
                        &*pool_program,
                        &[b"pl-price", inner.get(1).ok_or(BAD)?.address().as_ref()],
                    )
                && solana_sha256_hasher::hashv(&[
                    &data[108..data.len() - 40],
                    &data[data.len() - 8..],
                ])
                .to_bytes()
                    == s.book_hash =>
        {
            check(0, owner)?;
            check(1, derive(target.address(), &[b"book", &owner, &s.sheet[1]]))?;
            CREATE_BOOK_FLAGS
        }
        DEPOSIT | WITHDRAW => {
            check(0, owner)?;
            check(1, s.domain)?;
            check(2, s.sheet[0])?;
            check(4, s.mint)?;
            check(7, s.wallet)?;
            if data.len() != 16 || n()? == 0 {
                return Err(BAD);
            }
            if op == DEPOSIT {
                if !start || n()? > s.idle.saturating_sub(s.buffer) {
                    return Err(BAD);
                }
                s.idle -= n()?;
                DEPOSIT_FLAGS
            } else {
                // Returning free root cash to its exclusive LP treasury is safe for any caller.
                let balance = if s.legacy_shares.iter().any(|w| *w > 0) {
                    &mut s.recovered
                } else {
                    &mut s.idle
                };
                *balance = balance
                    .checked_add(n()?)
                    .filter(|n| *n <= LIMIT)
                    .ok_or(BAD)?;
                WITHDRAW_FLAGS
            }
        }
        OPEN_MAKER_LANE
            if start && data.len() == 24 && u64::from_le_bytes(field(data, 16)?) <= s.cap =>
        {
            check(1, owner)?;
            check(3, reg)?;
            check(4, s.sheet[0])?;
            check(5, s.market)?;
            check(7, s.sheet[1])?;
            check(8, s.sheet[2])?;
            check(9, s.producer)?;
            OPEN_MAKER_LANE_FLAGS
        }
        ADJUST_MAKER_CAPITAL if data.len() == 33 && n()? > 0 => {
            check(0, owner)?;
            check(1, s.domain)?;
            check(2, reg)?;
            check(3, s.sheet[0])?;
            check(4, s.sheet[2])?;
            check(5, s.sheet[1])?;
            if s.successor != [0; 32]
                || s.legacy_shares.iter().any(|w| *w > 0)
                || v.lane_active != 1
            {
                return Err(BAD);
            }
            match data[16] {
                1 if start && s.paused_slot == 0 => (),
                0 if operator => (),
                0 if b.eligible(Clock::get()?.slot)? && (v.safe_open_exit || v.clean) => {
                    // A permissionless crank releases only the missing funded portion of the queue.
                    let face = v.funded.checked_add(v.claims).ok_or(BAD)?;
                    let units = u128::try_from(face).map_err(|_| BAD)?;
                    let numerator = units.checked_mul(u128::from(b.queued()?)).ok_or(BAD)?;
                    let denominator = u128::from(b.supply()?)
                        .checked_mul(UNIT as u128)
                        .ok_or(BAD)?;
                    if denominator == 0 {
                        return Err(BAD);
                    }
                    let need = numerator
                        .div_ceil(denominator)
                        .saturating_sub(u128::from(s.idle) + u128::from(v.root_cash));
                    if u128::from(n()?) > need {
                        return Err(BAD);
                    }
                }
                _ => return Err(BAD),
            }
            // The setting of each fixed privilege comes from the merged IDL.
            // Remaining market, settlement and tick witnesses never receive the PDA signer.
            return invoke_with_witnesses(ADJUST_MAKER_CAPITAL_FLAGS);
        }
        RETIRE_MAKER_LANE | RELEASE_FLAT_MAKER_CAPITAL if exit && data.len() == 8 => {
            check(0, owner)?;
            check(2, reg)?;
            check(3, s.sheet[0])?;
            check(4, s.sheet[2])?;
            check(5, s.sheet[1])?;
            return invoke_with_witnesses(if op == RETIRE_MAKER_LANE {
                RETIRE_MAKER_LANE_FLAGS
            } else {
                RELEASE_FLAT_MAKER_CAPITAL_FLAGS
            });
        }
        RETIRE_MAKER if exit && data.len() == 8 => {
            check(0, owner)?;
            check(1, reg)?;
            check(2, s.sheet[0])?;
            RETIRE_MAKER_FLAGS
        }
        SET_DELEGATE
            if data.len() == 49
                && data[48] == 4
                && field::<32>(data, 8)? == actor.address().to_bytes()
                && (operator || v.flat_credit || (v.q == 0 && v.claims > 0)) =>
        {
            // A claims-only delegate can only pay the same financial account. Anyone may
            // take this restricted role during a payout transaction, including an offline operator's replacement.
            check(0, owner)?;
            check(1, s.sheet[0])?;
            SET_DELEGATE_FLAGS
        }
        _ => return Err(BAD),
    };
    invoke(target, inner, flags, auth.address(), data, seeds)
}

fn delegate(
    auth: &AccountView,
    root: &AccountView,
    target: &AccountView,
    seeds: &[Seed],
    key: Key,
    expiry: i64,
    flags: u8,
) -> Result<()> {
    if target.address() != &CLEARING {
        return Err(BAD);
    }
    let mut data = [0u8; 49];
    data[..8].copy_from_slice(&SET_DELEGATE);
    data[8..40].copy_from_slice(&key);
    data[40..48].copy_from_slice(&expiry.to_le_bytes());
    data[48] = flags;
    let metas = [
        InstructionAccount::readonly_signer(auth.address()),
        InstructionAccount::writable(root.address()),
    ];
    pinocchio::cpi::invoke_signed(
        &InstructionView {
            program_id: &CLEARING,
            accounts: &metas,
            data: &data,
        },
        &[auth, root],
        &[Signer::from(seeds)],
    )
}
pub fn begin(
    id: &Address,
    s: &mut State,
    b: &Book,
    actor: &AccountView,
    config: &AccountView,
    auth: &AccountView,
    rest: &[AccountView],
    seeds: &[Seed],
) -> Result<()> {
    if rest.len() != 9 {
        return Err(BAD);
    }
    let (finance, other) = rest.split_at(6);
    let [budget, sysvar, target] = other else {
        return Err(BAD);
    };
    let v = sheet::read(s, auth.address(), finance)?;
    let clock = Clock::get()?;
    if s.paused_slot == 0
        || clock.slot
            <= s.paused_slot
                .checked_add(u64::from(s.quote_ttl))
                .ok_or(BAD)?
        || s.winding
        || v.q == 0
        || !b.eligible(clock.slot)?
        || !shortfall(s, b, &v)?
        || sheet::queue_payable(s, b, &v, budget)?
    {
        return Err(BAD);
    }
    let sys = Instructions::try_from(sysvar)?;
    let current = sys.get_instruction_relative(0)?;
    let next = sys.get_instruction_relative(1)?;
    let finish = sys.get_instruction_relative(2)?;
    if current.get_program_id() != id
        || current.get_instruction_account_at(1)?.key != *config.address()
        || next.get_program_id() != &CLEARING
        || next.get_instruction_account_at(0)?.key != *actor.address()
        || next.get_instruction_account_at(9)?.key.to_bytes() != s.sheet[0]
        || finish.get_program_id() != id
        || finish.get_instruction_account_at(1)?.key != *config.address()
        || finish.get_instruction_data().len() != 9
        || finish.get_instruction_data()[8] != 8
        || u64::from_le_bytes(field(finish.get_instruction_data(), 0)?)
            != s.seq.checked_add(1).ok_or(BAD)?
    {
        return Err(BAD);
    }
    let data = next.get_instruction_data();
    if field::<8>(data, 0)? != UNWIND_MAKER
        || field::<4>(data, 43)? != s.mid.to_le_bytes()
        || data.get(47) != Some(&u8::from(v.q < 0))
    {
        return Err(BAD);
    }
    let qty = u64::from_le_bytes(field(data, 48)?);
    let all = u64::from_le_bytes(field(data, 56)?);
    let max_fee = u64::from_le_bytes(field(data, 64)?);
    if qty != v.q.unsigned_abs() || max_fee > s.fee {
        return Err(BAD);
    }
    let gross = u128::from(qty).checked_mul(v.mark as u128).ok_or(BAD)?;
    let scale = 10_000_000_000u128;
    if v.q < 0 {
        let ceiling = gross.checked_mul(u128::from(10_000 + s.slip)).ok_or(BAD)? / scale
            + u128::from(max_fee);
        if u128::from(all) > ceiling {
            return Err(BAD);
        }
    } else {
        let floor = gross
            .checked_mul(u128::from(10_000 - s.slip))
            .ok_or(BAD)?
            .div_ceil(scale)
            .saturating_sub(max_fee.into());
        if u128::from(all) < floor {
            return Err(BAD);
        }
    }
    delegate(
        auth,
        &finance[0],
        target,
        seeds,
        actor.address().to_bytes(),
        clock.unix_timestamp.checked_add(60).ok_or(BAD)?,
        8,
    )?;
    s.winding = true;
    s.loaned_signer = true;
    Ok(())
}
pub fn end(s: &mut State, auth: &AccountView, rest: &[AccountView], seeds: &[Seed]) -> Result<()> {
    let [root, target] = rest else {
        return Err(BAD);
    };
    if !s.winding || root.address().to_bytes() != s.sheet[0] {
        return Err(BAD);
    }
    delegate(auth, root, target, seeds, [0; 32], 0, 0)
}
