//! The controller signs only its own clearing operations. Orders remain top-level, V1 signed orders.
use super::*;
use finance::field;
use pinocchio::{
    cpi::{invoke_signed_with_bounds, Signer},
    instruction::{InstructionAccount, InstructionView},
    sysvars::instructions::Instructions,
};
use rivalt_vault_common::layout::*;

fn invoke(
    target: &AccountView,
    inputs: &[AccountView],
    flags: &[(bool, bool)],
    owner: &Address,
    seeds: &[Seed],
    data: &[u8],
) -> Result<()> {
    if target.address() != &CLEARING || !target.executable() || inputs.len() != flags.len() {
        return Err(BAD);
    }
    let metas = inputs
        .iter()
        .zip(flags)
        .map(|(a, &(w, s))| {
            if s && a.address() != owner {
                return Err(BAD);
            }
            Ok(InstructionAccount::new(a.address(), w, s))
        })
        .collect::<Result<Vec<_>>>()?;
    invoke_signed_with_bounds::<24, _>(
        &InstructionView {
            program_id: &CLEARING,
            accounts: &metas,
            data,
        },
        inputs,
        &[Signer::from(seeds)],
    )
}

pub fn owner_op(
    s: &mut State,
    auth: &AccountView,
    rest: &[AccountView],
    seeds: &[Seed],
    data: &[u8],
    may_allocate: bool,
) -> Result<()> {
    let [target, inner @ ..] = rest else {
        return Err(BAD);
    };
    let has = |i: usize, k: Key| inner.get(i).is_some_and(|a| a.address().to_bytes() == k);
    if !has(0, auth.address().to_bytes()) {
        return Err(BAD);
    }
    let op = field::<8>(data, 0)?;
    let n = || Ok::<u64, pinocchio::error::ProgramError>(u64::from_le_bytes(field(data, 8)?));
    let mut expanded;
    let flags = match op {
        CREATE_MARGIN
            if has(1, s.domain)
                && has(2, s.root)
                && data.len() == 13
                && field::<4>(data, 8)? == s.id.to_le_bytes()
                && data[12] == 0 =>
        {
            CREATE_MARGIN_FLAGS
        }
        CREATE_ISOLATED_POSITION
            if has(1, s.root) && has(2, s.market) && has(3, s.position) && data[8..] == [0, 0] =>
        {
            CREATE_ISOLATED_POSITION_FLAGS
        }
        DEPOSIT | WITHDRAW
            if has(1, s.domain)
                && has(2, s.root)
                && has(4, s.mint)
                && has(7, s.wallet)
                && data.len() == 16
                && n()? > 0 =>
        {
            if op == DEPOSIT {
                if !may_allocate {
                    return Err(BAD);
                }
                s.idle = s.idle.checked_sub(n()?).ok_or(BAD)?;
                DEPOSIT_FLAGS
            } else {
                s.idle = s
                    .idle
                    .checked_add(n()?)
                    .filter(|v| *v <= LIMIT)
                    .ok_or(BAD)?;
                WITHDRAW_FLAGS
            }
        }
        MOVE_ISOLATED_CASH
            if has(1, s.root)
                && has(2, s.position)
                && data.len() == 17
                && n()? > 0
                && (data[16] == 0 || (data[16] == 1 && may_allocate)) =>
        {
            MOVE_ISOLATED_CASH_FLAGS
        }
        RELEASE_POSITION_CASH
            if has(1, s.domain)
                && has(2, s.root)
                && has(3, s.position)
                && has(5, s.record)
                && data.len() == 16
                && n()? > 0 =>
        {
            expanded = RELEASE_POSITION_CASH_FLAGS.to_vec();
            expanded.extend(
                inner
                    .get(expanded.len()..)
                    .ok_or(BAD)?
                    .iter()
                    .map(|a| (a.is_writable(), false)),
            );
            &expanded
        }
        _ => return Err(BAD),
    };
    invoke(target, inner, flags, auth.address(), seeds, data)
}

pub fn delegate(
    auth: &AccountView,
    root: &AccountView,
    target: &AccountView,
    seeds: &[Seed],
    key: Key,
    expiry: i64,
    flags: u8,
) -> Result<()> {
    if target.address() != &CLEARING || !target.executable() {
        return Err(BAD);
    }
    let mut data = [0; 49];
    data[..8].copy_from_slice(&SET_DELEGATE);
    data[8..40].copy_from_slice(&key);
    data[40..48].copy_from_slice(&expiry.to_le_bytes());
    data[48] = flags;
    pinocchio::cpi::invoke_signed(
        &InstructionView {
            program_id: &CLEARING,
            accounts: &[
                InstructionAccount::readonly_signer(auth.address()),
                InstructionAccount::writable(root.address()),
            ],
            data: &data,
        },
        &[auth, root],
        &[Signer::from(seeds)],
    )
}

pub fn begin(
    id: &Address,
    s: &State,
    actor: &AccountView,
    config: &AccountView,
    auth: &AccountView,
    rest: &[AccountView],
    seeds: &[Seed],
    clock: &Clock,
    reduce_only: bool,
) -> Result<()> {
    let [root, pos, risk, market_state, sysvar, target] = rest else {
        return Err(BAD);
    };
    let q = finance::position(s, auth.address(), root, pos)?.q;
    let mark = finance::lot_mark(s, risk, market_state, clock)?;
    let instructions = Instructions::try_from(sysvar)?;
    let current = instructions.get_instruction_relative(0)?;
    let next = instructions.get_instruction_relative(1)?;
    let end = instructions.get_instruction_relative(2)?;
    // Validate the complete adjacent grant/order/revoke envelope including configuration,
    // caller, target root and the expected end instruction sequence and action.
    if current.get_program_id() != id
        || current.get_instruction_account_at(1)?.key != *config.address()
        || next.get_program_id() != &CLEARING
        || next.get_instruction_account_at(0)?.key != *actor.address()
        || next.get_instruction_account_at(9)?.key.to_bytes() != s.root
        || next.get_instruction_account_at(10)?.key.to_bytes() != s.record
        || end.get_program_id() != id
        || end.get_instruction_account_at(0)?.key != *actor.address()
        || end.get_instruction_account_at(1)?.key != *config.address()
        || end.get_instruction_account_at(2)?.key != *auth.address()
        || end.get_instruction_account_at(3)?.key.to_bytes() != s.root
        || end.get_instruction_account_at(4)?.key != CLEARING
        || end.get_instruction_data() != end_bytes(s.seq.checked_add(1).ok_or(BAD)?).as_slice()
    {
        return Err(BAD);
    }
    let d = next.get_instruction_data();
    if !matches!(
        field(d, 0)?,
        EXECUTE_ROUTE | EXECUTE_BEST | EXECUTE_BEST_OF_MENU
    ) || field::<4>(d, 43)? != s.mid.to_le_bytes()
    {
        return Err(BAD);
    }
    let buy = *d.get(47).ok_or(BAD)?;
    let qty = u64::from_le_bytes(field(d, 48)?);
    let all_in = u128::from(u64::from_le_bytes(field(d, 56)?));
    let fee = u64::from_le_bytes(field(d, 64)?);
    let delta = i64::try_from(qty).map_err(|_| BAD)?;
    let post = q
        .checked_add(if buy == 1 { delta } else { -delta })
        .ok_or(BAD)?;
    if buy > 1
        || qty == 0
        || qty > s.cap
        || post.unsigned_abs() > s.cap
        || fee > s.fee
        || (reduce_only
            && (post.unsigned_abs() >= q.unsigned_abs()
                || (post != 0 && post.signum() != q.signum())))
    {
        return Err(BAD);
    }
    let gross = u128::from(qty).checked_mul(mark).ok_or(BAD)?;
    let den = 10_000_000_000u128;
    let ceiling =
        gross.checked_mul(10_000 + u128::from(s.slip)).ok_or(BAD)? / den + u128::from(fee);
    let floor = gross
        .checked_mul(10_000 - u128::from(s.slip))
        .ok_or(BAD)?
        .div_ceil(den);
    if (buy == 1 && all_in > ceiling)
        || (buy == 0 && all_in < floor.saturating_sub(u128::from(fee)))
    {
        return Err(BAD);
    }
    delegate(
        auth,
        root,
        target,
        seeds,
        actor.address().to_bytes(),
        clock.unix_timestamp.checked_add(60).ok_or(BAD)?,
        1,
    )
}
