//! Permissionless oracle-to-anchor crank. Its PDA can sign only a canonical price publication.
use pinocchio::{
    cpi::{invoke_signed, Seed, Signer},
    error::ProgramError,
    instruction::{InstructionAccount, InstructionView},
    sysvars::{clock::Clock, Sysvar},
    AccountView, Address, ProgramResult,
};
#[cfg(not(feature="no-entrypoint"))]
pinocchio::entrypoint!(publish);
include!(concat!(env!("OUT_DIR"), "/layout.rs"));
const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const MAKER_A: Address = Address::from_str_const("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU");
const MAKER_B: Address = Address::from_str_const("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe");
const BAD: ProgramError = ProgramError::InvalidAccountData;
fn field<const N: usize>(d: &[u8], i: usize) -> Result<[u8; N], ProgramError> {
    d.get(i..i + N).and_then(|v| v.try_into().ok()).ok_or(BAD)
}

pub fn publish(id: &Address, accounts: &mut [AccountView], data: &[u8]) -> ProgramResult {
    use marketriskentry as risk;
    let [r, st, b, p, updater, producer] = accounts else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    if !data.is_empty()
        || !producer.executable()
        || ![MAKER_A, MAKER_B].contains(producer.address())
        || !r.owned_by(&CLEARING)
        || !st.owned_by(&CLEARING)
        || !b.owned_by(producer.address())
        || !p.owned_by(producer.address())
    {
        return Err(BAD);
    }
    let (authority, bump) = Address::find_program_address(&[b"pl-price", b.address().as_ref()], id);
    if updater.address() != &authority {
        return Err(ProgramError::InvalidSeeds);
    }
    let rd = r.try_borrow()?;
    let state = st.try_borrow()?;
    let bk = b.try_borrow()?;
    let price = p.try_borrow()?;
    let market = field::<32>(&rd, risk::MARKET)?;
    let market_id = field::<4>(&rd, risk::MARKET_ID)?;
    if field(&rd, 0)? != risk::DISC
        || field(&state, 0)? != marketstate::DISC
        || field(&bk, 0)? != book::DISC
        || field(&price, 0)? != price::DISC
        || field(&rd, risk::VERSION)? != [7]
        || field(&state, marketstate::VERSION)? != [7]
        || field(&rd, risk::PROFILE)? != [2]
        || field(&state, marketstate::STATUS)? != [2]
        || field(&rd, risk::SETTLEMENT_STATUS)? != [0]
        || field(&bk, book::MARKET)? != market
        || field(&state, marketstate::MARKET)? != market
        || field::<32>(&bk, book::DOMAIN)? != field(&rd, risk::DOMAIN)?
        || field::<8>(&state, marketstate::REVISION)? != field(&rd, risk::CONFIG_REVISION)?
        || field::<32>(&bk, book::UPDATER)? != authority.to_bytes()
        || *r.address()
            != Address::find_program_address(
                &[b"risk_snap", &0_u16.to_le_bytes(), &market_id],
                &CLEARING,
            )
            .0
        || *st.address() != Address::find_program_address(&[b"mstate", &market_id], &CLEARING).0
    {
        return Err(BAD);
    }
    let now = Clock::get()?;
    let timestamp = i64::from_le_bytes(field(&rd, risk::PUBLISH_TIME)?);
    let slot = u64::from_le_bytes(field(&rd, risk::PUBLISH_SLOT)?);
    let mark = i128::from_le_bytes(field(&rd, risk::PRICE)?);
    let conf = u128::from_le_bytes(field(&rd, risk::CONFIDENCE)?);
    if !matches!(now.slot.checked_sub(slot), Some(0..=32))
        || !matches!(now.unix_timestamp.checked_sub(timestamp), Some(0..=15))
        || now.unix_timestamp >= i64::from_le_bytes(field(&rd, risk::NEXT_FUNDING_TIME)?)
        || !(1_000_000..=1_000_000_000_000).contains(&mark)
        || conf > (mark as u128) / 100
        || u64::from_le_bytes(field(&rd, risk::SOURCE_SEQUENCE)?) == 0
    {
        return Err(BAD);
    }
    let mut ix = [0_u8; 32];
    ix[..8].copy_from_slice(&PUBLISH);
    ix[8..16].copy_from_slice(&field::<8>(&bk, book::STRUCTURAL_EPOCH)?);
    ix[16..24].copy_from_slice(&field::<8>(&price, price::SEQUENCE)?);
    ix[24..].copy_from_slice(&((mark / 1_000_000) as u64).to_le_bytes());
    drop((rd, state, bk, price));
    let seed = [bump];
    let seeds = [
        Seed::from(b"pl-price".as_slice()),
        Seed::from(b.address().as_ref()),
        Seed::from(&seed[..]),
    ];
    let metas = [
        InstructionAccount::new(updater.address(), false, true),
        InstructionAccount::new(b.address(), false, false),
        InstructionAccount::new(p.address(), true, false),
    ];
    invoke_signed(
        &InstructionView {
            program_id: producer.address(),
            accounts: &metas,
            data: &ix,
        },
        &[&*updater, &*b, &*p],
        &[Signer::from(&seeds[..])],
    )
}
