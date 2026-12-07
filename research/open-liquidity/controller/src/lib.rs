//! Sponsor-owned fixture. No LP shares or custody transfer instruction.
use pinocchio::{
    cpi::{invoke_signed_with_bounds, Seed, Signer},
    error::ProgramError,
    instruction::{InstructionAccount, InstructionView},
    AccountView, Address, ProgramResult,
};
pinocchio::entrypoint!(process);
include!(concat!(env!("OUT_DIR"), "/ops.rs"));

const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const MAKER_A: Address = Address::from_str_const("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU");
const MAKER_B: Address = Address::from_str_const("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe");
const SCOPE: usize = 12 * 32;
const SIZE: usize = 1 + 8 + 32 + SCOPE;
const OWNER: u8 = 250;
const CHECKED_BY_CALLEE: u8 = 255;

pub fn process(id: &Address, accounts: &mut [AccountView], data: &[u8]) -> ProgramResult {
    let [operator, config, authority, tail @ ..] = accounts else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    if !operator.is_signer()
        || !config.owned_by(id)
        || !config.is_writable()
        || config.data_len() != SIZE
    {
        return Err(ProgramError::InvalidAccountData);
    }
    let (owner, bump) =
        Address::find_program_address(&[b"pl-owner", config.address().as_ref()], id);
    if authority.address() != &owner {
        return Err(ProgramError::InvalidSeeds);
    }
    if data.first() == Some(&0) {
        if !config.is_signer() || !tail.is_empty() || data.len() != 1 + SCOPE {
            return Err(ProgramError::InvalidInstructionData);
        }
        let mut state = config.try_borrow_mut()?;
        if state.iter().any(|b| *b != 0) {
            return Err(ProgramError::AccountAlreadyInitialized);
        }
        state[0] = 1;
        state[9..41].copy_from_slice(operator.address().as_ref());
        state[41..].copy_from_slice(&data[1..]);
        return Ok(());
    }
    let [target, inputs @ ..] = tail else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    if data.first() != Some(&1) || data.len() < 17 || !target.executable() {
        return Err(ProgramError::InvalidInstructionData);
    }
    let seq = u64::from_le_bytes(data[1..9].try_into().unwrap());
    let inner = &data[9..];
    let maker = target.address() == &MAKER_A || target.address() == &MAKER_B;
    if !maker && target.address() != &CLEARING {
        return Err(ProgramError::IncorrectProgramId);
    }
    let specs = specification(maker, &inner[..8]).ok_or(ProgramError::InvalidInstructionData)?;
    if inputs.len() != specs.len() {
        return Err(ProgramError::InvalidArgument);
    }
    let state = config.try_borrow()?;
    if state[0] != 1
        || &state[9..41] != operator.address().as_ref()
        || state[1..9] != seq.to_le_bytes()
    {
        return Err(ProgramError::InvalidAccountData);
    }
    let keys = &state[41..];
    if maker && &keys[11 * 32..12 * 32] != target.address().as_ref() {
        return Err(ProgramError::IncorrectProgramId);
    }
    let mut metas = Vec::with_capacity(inputs.len());
    for ((scope, writable, signer), acc) in specs.iter().copied().zip(inputs.iter()) {
        if scope == OWNER && acc.address() != &owner {
            return Err(ProgramError::IllegalOwner);
        }
        if scope != OWNER && scope != CHECKED_BY_CALLEE {
            let i = usize::from(scope) * 32;
            if &keys[i..i + 32] != acc.address().as_ref() {
                return Err(ProgramError::InvalidArgument);
            }
        }
        metas.push(InstructionAccount::new(acc.address(), writable, signer));
    }
    // The sponsor may grant the operator claims (4) and research-only unwind (8).
    if inner[..8] == SET_DELEGATE
        && (inner.len() != 49
            || !matches!(inner[48], 4 | 8 | 12)
            || &inner[8..40] != operator.address().as_ref())
    {
        return Err(ProgramError::InvalidInstructionData);
    }
    drop(state);
    let bump_seed = [bump];
    let seeds = [
        Seed::from(b"pl-owner".as_slice()),
        Seed::from(config.address().as_ref()),
        Seed::from(&bump_seed[..]),
    ];
    invoke_signed_with_bounds::<16, _>(
        &InstructionView {
            program_id: target.address(),
            accounts: &metas,
            data: inner,
        },
        inputs,
        &[Signer::from(&seeds[..])],
    )?;
    config.try_borrow_mut()?[1..9].copy_from_slice(
        &seq.checked_add(1)
            .ok_or(ProgramError::ArithmeticOverflow)?
            .to_le_bytes(),
    );
    Ok(())
}
const SET_DELEGATE: [u8; 8] = [242, 30, 46, 76, 108, 235, 128, 181];
