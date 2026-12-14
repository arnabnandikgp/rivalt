//! Private-bank fixture. Each sponsor controls a separate system-owned PDA.
//! The fixture accepts no third-party deposits or investor mandates.
use pinocchio::{
    cpi::{invoke_signed_with_bounds, Seed, Signer},
    error::ProgramError,
    instruction::{InstructionAccount, InstructionView},
    AccountView, Address, ProgramResult,
};

pinocchio::entrypoint!(process);
include!(concat!(env!("OUT_DIR"), "/privileges.rs"));
const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");

fn process(id: &Address, accounts: &mut [AccountView], data: &[u8]) -> ProgramResult {
    let [sponsor, clearing, owner, ..] = &*accounts else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    if !sponsor.is_signer() {
        return Err(ProgramError::MissingRequiredSignature);
    }
    if clearing.address() != &CLEARING || !clearing.executable() {
        return Err(ProgramError::IncorrectProgramId);
    }
    let (expected, bump) =
        Address::find_program_address(&[b"trader", sponsor.address().as_ref()], id);
    if owner.address() != &expected {
        return Err(ProgramError::InvalidSeeds);
    }
    let flags = privileges(data.get(..8).ok_or(ProgramError::InvalidInstructionData)?)
        .ok_or(ProgramError::InvalidInstructionData)?;
    let inputs = &accounts[2..];
    if inputs.len() != flags.len() {
        return Err(ProgramError::InvalidArgument);
    }
    let metas: Vec<_> = inputs
        .iter()
        .zip(flags)
        .map(|(a, &(write, sign))| InstructionAccount::new(a.address(), write, sign))
        .collect();
    let bump = [bump];
    let seeds = [
        Seed::from(b"trader".as_slice()),
        Seed::from(sponsor.address().as_ref()),
        Seed::from(&bump[..]),
    ];
    invoke_signed_with_bounds::<9, _>(
        &InstructionView {
            program_id: &CLEARING,
            accounts: &metas,
            data,
        },
        inputs,
        &[Signer::from(&seeds[..])],
    )
}
