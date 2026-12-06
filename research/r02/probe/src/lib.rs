//! Research-only SBF programs. No release program imports this crate.
#![allow(unexpected_cfgs)]
use pinocchio::{
    account_info::AccountInfo, program_error::ProgramError, pubkey::Pubkey, ProgramResult,
};
use solana_sha256_hasher::hash;

#[cfg(any(feature = "binding", test, kani))]
mod surface;
mod wire;
use wire::*;

#[cfg(feature = "gateway")]
mod gateway;
#[cfg(any(feature = "canonical", feature = "contextual", feature = "stepbook"))]
mod producer;

#[cfg(feature = "finance")]
mod finance;
#[cfg(feature = "refinement")]
mod refinement;
#[cfg(feature = "routing")]
mod routing;
#[cfg(feature = "routing")]
pinocchio::entrypoint!(gateway::process, 48);
#[cfg(all(feature = "finance", not(feature = "routing")))]
pinocchio::entrypoint!(gateway::process, 12);
#[cfg(all(feature = "binding", not(feature = "finance")))]
pinocchio::entrypoint!(gateway::process, 10);
#[cfg(all(feature = "gateway", not(feature = "binding")))]
pinocchio::entrypoint!(gateway::process, 9);
#[cfg(any(feature = "canonical", feature = "contextual", feature = "stepbook"))]
pinocchio::entrypoint!(producer::process, 4);

fn require(ok: bool, code: u32) -> ProgramResult {
    if ok {
        Ok(())
    } else {
        Err(ProgramError::Custom(code))
    }
}

fn num(data: &[u8], at: usize) -> u64 {
    u64::from_le_bytes(data[at..at + 8].try_into().unwrap())
}
fn put(data: &mut [u8], at: usize, n: u64) {
    data[at..at + 8].copy_from_slice(&n.to_le_bytes());
}
fn key(data: &mut [u8], at: usize, k: &[u8]) {
    data[at..at + 32].copy_from_slice(k);
}

#[cfg(any(test, kani))]
mod checks;
