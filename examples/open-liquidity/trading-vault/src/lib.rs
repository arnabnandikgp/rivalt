//! External, fixed-term managed trading example. Share accounting and the mandate live here.
//! The ordinary Rivalt trader owns one isolated position and clears against willing makers.
mod book;
mod finance;
mod operations;
use book::Book;
use borsh::{BorshDeserialize, BorshSerialize};
use pinocchio::{
    cpi::Seed,
    sysvars::{clock::Clock, Sysvar},
    AccountView, Address,
};
use rivalt_vault_common::{
    epoch::{Key, Result, BAD, LIMIT},
    token,
};
pinocchio::entrypoint!(process);
const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const SIZE: usize = 768;

#[derive(BorshSerialize, BorshDeserialize)]
struct State {
    magic: [u8; 4],
    seq: u64,
    manager: Key,
    mint: Key,
    wallet: Key,
    domain: Key,
    market: Key,
    mid: u32,
    id: u32,
    root: Key,
    position: Key,
    record: Key,
    entry_end: u64,
    maturity: u64,
    cap: u64,
    slip: u16,
    fee: u64,
    idle: u64,
    loaned: bool,
    book: Book,
    retired: bool,
}
#[derive(BorshDeserialize, BorshSerialize)]
enum Action {
    Init {
        mid: u32,
        id: u32,
        entry_end: u64,
        maturity: u64,
        cap: u64,
        slip: u16,
        fee: u64,
    },
    Subscribe {
        atoms: u64,
    },
    CancelSubscription,
    OwnerOperation {
        data: Vec<u8>,
    },
    BeginOrder,
    EndOrder,
    ClaimAuthority,
    Distribute,
    Claim {
        atoms: u64,
    },
    Assign {
        recipient: Key,
        numerator: u128,
    },
    Retire,
}
fn derive(id: &Address, seeds: &[&[u8]]) -> Key {
    Address::find_program_address(seeds, id).0.to_bytes()
}
fn end_bytes(seq: u64) -> Vec<u8> {
    let mut bytes = seq.to_le_bytes().to_vec();
    Action::EndOrder
        .serialize(&mut bytes)
        .expect("one enum tag into Vec");
    bytes
}

#[inline(never)]
fn process(id: &Address, accounts: &mut [AccountView], data: &[u8]) -> Result<()> {
    let [actor, config, auth, rest @ ..] = accounts else {
        return Err(BAD);
    };
    if !actor.is_signer()
        || !config.owned_by(id)
        || config.data_len() != SIZE
        || !config.is_writable()
    {
        return Err(BAD);
    }
    let expected = u64::from_le_bytes(finance::field(data, 0)?);
    let action = Action::try_from_slice(&data[8..]).map_err(|_| BAD)?;
    let (owner, bump) =
        Address::find_program_address(&[b"trading-vault", config.address().as_ref()], id);
    if auth.address() != &owner {
        return Err(BAD);
    }
    let bump = [bump];
    let seeds = [
        Seed::from(b"trading-vault".as_slice()),
        Seed::from(config.address().as_ref()),
        Seed::from(&bump[..]),
    ];
    let clock = Clock::get()?;
    if let Action::Init {
        mid,
        id: root_id,
        entry_end,
        maturity,
        cap,
        slip,
        fee,
    } = action
    {
        let [domain, wallet] = rest else {
            return Err(BAD);
        };
        if !config.is_signer()
            || expected != 0
            || config.try_borrow()?.iter().any(|v| *v != 0)
            || clock.slot >= entry_end
            || entry_end >= maturity
            || cap == 0
            || cap > 100_000_000
            || slip > 10_000
            || fee > LIMIT
        {
            return Err(BAD);
        }
        let mint = finance::mint(domain)?;
        token::amount(wallet, &mint, &owner, true)?;
        let root = derive(
            &CLEARING,
            &[b"margin", owner.as_ref(), &root_id.to_le_bytes()],
        );
        let position = derive(&CLEARING, &[b"iso", &root, &mid.to_le_bytes(), &[0; 2]]);
        let s = State {
            magic: *b"OLTV",
            seq: 1,
            manager: actor.address().to_bytes(),
            mint,
            wallet: wallet.address().to_bytes(),
            domain: domain.address().to_bytes(),
            market: derive(&CLEARING, &[b"market", &mid.to_le_bytes()]),
            mid,
            id: root_id,
            root,
            position,
            record: derive(&CLEARING, &[b"exec", &position]),
            entry_end,
            maturity,
            cap,
            slip,
            fee,
            idle: 0,
            loaned: false,
            book: Book::default(),
            retired: false,
        };
        return s
            .serialize(&mut &mut config.try_borrow_mut()?[..])
            .map_err(|_| BAD);
    }
    let mut s = Box::new(State::deserialize(&mut &config.try_borrow()?[..]).map_err(|_| BAD)?);
    if s.retired
        || s.magic != *b"OLTV"
        || s.seq != expected
        || (s.loaned && !matches!(action, Action::EndOrder))
    {
        return Err(BAD);
    }
    let who = actor.address().to_bytes();
    let entry = clock.slot < s.entry_end;
    let mature = clock.slot >= s.maturity;
    let manager = who == s.manager;
    match action {
        Action::Subscribe { .. } | Action::CancelSubscription | Action::Claim { .. } => {
            let [wallet, investor, program] = rest else {
                return Err(BAD);
            };
            if wallet.address().to_bytes() != s.wallet {
                return Err(BAD);
            }
            let physical = token::amount(wallet, &s.mint, &owner, true)?;
            if physical < s.idle.checked_add(s.book.escrow).ok_or(BAD)? {
                return Err(BAD);
            }
            token::amount(investor, &s.mint, actor.address(), false)?;
            match action {
                Action::Subscribe { atoms } if entry => {
                    s.book.subscribe(who, atoms)?;
                    s.idle = s.idle.checked_add(atoms).ok_or(BAD)?;
                    token::transfer(investor, wallet, actor, program, atoms, None)?;
                }
                Action::CancelSubscription if entry => {
                    let atoms = s.book.cancel(who)?;
                    s.idle = s.idle.checked_sub(atoms).ok_or(BAD)?;
                    token::transfer(wallet, investor, auth, program, atoms, Some(&seeds))?;
                }
                Action::Claim { atoms } if mature => {
                    s.book.claim(who, atoms)?;
                    token::transfer(wallet, investor, auth, program, atoms, Some(&seeds))?;
                }
                _ => return Err(BAD),
            }
        }
        Action::OwnerOperation { data } => {
            if !manager && !mature {
                return Err(BAD);
            }
            operations::owner_op(
                &mut s,
                auth,
                rest,
                &seeds,
                &data,
                manager && !entry && !mature,
            )?;
        }
        Action::BeginOrder => {
            if entry || (!mature && !manager) || s.book.supply == 0 {
                return Err(BAD);
            }
            operations::begin(id, &s, actor, config, auth, rest, &seeds, &clock, mature)?;
            s.loaned = true;
        }
        Action::EndOrder | Action::ClaimAuthority => {
            let [root, target] = rest else {
                return Err(BAD);
            };
            if root.address().to_bytes() != s.root {
                return Err(BAD);
            }
            if matches!(action, Action::EndOrder) {
                if !s.loaned {
                    return Err(BAD);
                }
                operations::delegate(auth, root, target, &seeds, [0; 32], 0, 0)?;
                s.loaned = false;
            } else {
                if !mature && !manager {
                    return Err(BAD);
                }
                operations::delegate(
                    auth,
                    root,
                    target,
                    &seeds,
                    who,
                    clock.unix_timestamp.checked_add(60).ok_or(BAD)?,
                    4,
                )?;
            }
        }
        Action::Distribute => {
            let [root, pos, wallet] = rest else {
                return Err(BAD);
            };
            if !mature
                || wallet.address().to_bytes() != s.wallet
                || token::amount(wallet, &s.mint, &owner, true)?
                    < s.idle.checked_add(s.book.escrow).ok_or(BAD)?
                || !finance::position(&s, &owner, root, pos)?.free
            {
                return Err(BAD);
            }
            s.book.distribute(s.idle)?;
            s.idle = 0;
        }
        Action::Retire => {
            let [root, pos, residual] = rest else {
                return Err(BAD);
            };
            if !mature
                || s.idle != 0
                || s.book.escrow != 0
                || !finance::position(&s, &owner, root, pos)?.empty
                || !finance::residual_discharged(&s, &owner, residual)?
            {
                return Err(BAD);
            }
            s.book = Book::default();
            s.retired = true;
        }
        Action::Assign {
            recipient,
            numerator,
        } if mature && rest.is_empty() => s.book.assign(who, recipient, numerator)?,
        _ => return Err(BAD),
    }
    s.seq = s.seq.checked_add(1).ok_or(BAD)?;
    s.serialize(&mut &mut config.try_borrow_mut()?[..])
        .map_err(|_| BAD)
}
#[cfg(test)]
mod reference_tests;
