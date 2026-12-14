use crate::epoch::{Result, BAD};
use pinocchio::{
    cpi::{invoke_signed, Seed, Signer},
    instruction::{InstructionAccount, InstructionView},
    AccountView, Address,
};
pub const TOKEN: Address = Address::from_str_const("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");
pub fn amount(a: &AccountView, mint: &[u8; 32], owner: &Address, custody: bool) -> Result<u64> {
    if !a.owned_by(&TOKEN) {
        return Err(BAD);
    }
    let d = a.try_borrow()?;
    if d.len() != 165
        || d[..32] != *mint
        || &d[32..64] != owner.as_ref()
        || d[108] != 1
        || (custody && (d[72..76] != [0; 4] || d[129..133] != [0; 4] || d[109..113] != [0; 4]))
    {
        return Err(BAD);
    }
    Ok(u64::from_le_bytes(d[64..72].try_into().unwrap()))
}
pub fn transfer(
    from: &AccountView,
    to: &AccountView,
    auth: &AccountView,
    target: &AccountView,
    n: u64,
    seeds: Option<&[Seed]>,
) -> Result<()> {
    if n == 0
        || from.address() == to.address()
        || target.address() != &TOKEN
        || !target.executable()
    {
        return Err(BAD);
    }
    let mut data = [3u8; 9];
    data[1..].copy_from_slice(&n.to_le_bytes());
    let meta = [
        InstructionAccount::new(from.address(), true, false),
        InstructionAccount::new(to.address(), true, false),
        InstructionAccount::new(auth.address(), false, true),
    ];
    let ix = InstructionView {
        program_id: &TOKEN,
        accounts: &meta,
        data: &data,
    };
    let accounts = [from, to, auth];
    if let Some(seeds) = seeds {
        invoke_signed(&ix, &accounts, &[Signer::from(seeds)])
    } else {
        invoke_signed(&ix, &accounts, &[])
    }
}
pub fn close(
    wallet: &AccountView,
    refund: &AccountView,
    auth: &AccountView,
    program: &AccountView,
    seeds: &[Seed],
) -> Result<()> {
    if program.address() != &TOKEN || !program.executable() {
        return Err(BAD);
    }
    let meta = [
        InstructionAccount::writable(wallet.address()),
        InstructionAccount::writable(refund.address()),
        InstructionAccount::readonly_signer(auth.address()),
    ];
    let ix = InstructionView {
        program_id: &TOKEN,
        accounts: &meta,
        data: &[9],
    };
    invoke_signed(&ix, &[wallet, refund, auth], &[Signer::from(seeds)])
}
