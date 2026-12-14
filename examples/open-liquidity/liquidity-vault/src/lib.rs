//! Reference liquidity vault with nontransferable LP shares and clearing-authenticated valuation.
pub use rivalt_vault_common::epoch;
mod maker;
mod sheet;
mod successor;
use borsh::{BorshDeserialize, BorshSerialize};
use epoch::{Book, Key, Member, Result, BAD, LIMIT, MEMBERS};
use pinocchio::{
    cpi::Seed,
    sysvars::{clock::Clock, Sysvar},
    AccountView, Address,
};
use rivalt_vault_common::token;
pinocchio::entrypoint!(process);
const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const POOL_BYTES: usize = 1280;
const TAIL_BYTES: usize = 512;

#[derive(Clone, BorshSerialize, BorshDeserialize)]
pub struct State {
    magic: [u8; 4],
    seq: u64,
    operator: Key,
    mint: Key,
    wallet: Key,
    domain: Key,
    market: Key,
    mid: u32,
    registry: u32,
    sheet: [Key; 6],
    book_hash: Key,
    producer: Key,
    threshold: u16,
    wait: u64,
    slip: u16,
    fee: u64,
    cap: u64,
    idle: u64,
    closed: bool,
    winding: bool,
    members: [Member; MEMBERS],
    legacy_owners: [Key; MEMBERS],
    legacy_shares: [u64; MEMBERS],
    recovered: u64,
    origin: Key,
    successor: Key,
    buffer: u64,
    paused_slot: u64,
    quote_ttl: u16,
    loaned_signer: bool,
}
#[derive(BorshSerialize, BorshDeserialize)]
struct Tail {
    magic: [u8; 4],
    seq: u64,
    pool: Key,
    mint: Key,
    wallet: Key,
    refund: Key,
    denominator: u128,
    owners: [Key; MEMBERS],
    rights: [u128; MEMBERS],
}

fn read<T: BorshDeserialize>(
    a: &AccountView,
    id: &Address,
    size: usize,
    magic: &[u8; 4],
) -> Result<T> {
    if !a.owned_by(id) || a.data_len() != size {
        return Err(BAD);
    }
    let d = a.try_borrow()?;
    if &d[..4] != magic {
        return Err(BAD);
    }
    T::deserialize(&mut &d[..]).map_err(|_| BAD)
}
fn write<T: BorshSerialize>(a: &mut AccountView, v: &T) -> Result<()> {
    if !a.is_writable() {
        return Err(BAD);
    }
    v.serialize(&mut &mut a.try_borrow_mut()?[..])
        .map_err(|_| BAD)
}
fn blank(a: &AccountView, id: &Address, size: usize) -> Result<()> {
    if !a.is_signer()
        || !a.owned_by(id)
        || a.data_len() != size
        || a.try_borrow()?.iter().any(|v| *v != 0)
    {
        return Err(BAD);
    }
    Ok(())
}
fn derive(id: &Address, seeds: &[&[u8]]) -> Key {
    Address::find_program_address(seeds, id).0.to_bytes()
}

#[derive(BorshDeserialize)]
enum Action {
    Init {
        market: u32,
        registry: u32,
        threshold: u16,
        wait: u64,
        slip: u16,
        fee: u64,
        cap: u64,
        book_hash: Key,
        producer: Key,
        buffer: u64,
        quote_ttl: u16,
    },
    Subscribe {
        amount: u64,
        minimum: u64,
    },
    CancelDeposit,
    Request {
        shares: u64,
    },
    CancelExit,
    Settle {
        retiring: bool,
    },
    Maker {
        data: Vec<u8>,
    },
    BeginUnwind,
    EndUnwind,
    CollectTail {
        amount: u64,
    },
    AssignTail {
        recipient: Key,
        numerator: u128,
    },
    CloseTail,
    ParkClaims,
    PayRecovery,
    FinishRecovery,
    Rotate {
        registry: u32,
    },
    Publish,
    Pause {
        on: bool,
    },
}
#[inline(never)]
fn process(id: &Address, accounts: &mut [AccountView], data: &[u8]) -> Result<()> {
    if data.len() < 9 {
        return Err(BAD);
    }
    let expected = u64::from_le_bytes(data[..8].try_into().unwrap());
    let action = Action::try_from_slice(&data[8..]).map_err(|_| BAD)?;
    let [actor, config, authority, rest @ ..] = accounts else {
        return Err(BAD);
    };
    if !actor.is_signer() || (!matches!(action, Action::Publish) && !config.is_writable()) {
        return Err(BAD);
    }
    if matches!(
        action,
        Action::CollectTail { .. } | Action::AssignTail { .. } | Action::CloseTail
    ) {
        return tail_action(id, actor, config, authority, rest, expected, action);
    }
    let (owner, bump) =
        Address::find_program_address(&[b"pl-owner", config.address().as_ref()], id);
    if authority.address() != &owner {
        return Err(BAD);
    }
    let bump = [bump];
    let seeds = [
        Seed::from(b"pl-owner".as_slice()),
        Seed::from(config.address().as_ref()),
        Seed::from(&bump[..]),
    ];
    if let Action::Init {
        market: mid,
        registry,
        threshold,
        wait,
        slip,
        fee,
        cap,
        book_hash,
        producer,
        buffer,
        quote_ttl,
    } = action
    {
        let [domain, wallet] = rest else {
            return Err(BAD);
        };
        blank(config, id, POOL_BYTES)?;
        if ![
            Address::from_str_const("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU").to_bytes(),
            Address::from_str_const("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe").to_bytes(),
        ]
        .contains(&producer)
            || expected != 0
            || !(1..=10_000).contains(&threshold)
            || wait == 0
            || slip > 10_000
            || fee == 0
            || cap == 0
            || cap > LIMIT
            || buffer > LIMIT
            || !(1..=800).contains(&quote_ttl)
            || domain.address().to_bytes() != derive(&CLEARING, &[b"domain", &0u16.to_le_bytes()])
            || !domain.owned_by(&CLEARING)
        {
            return Err(BAD);
        }
        let d = domain.try_borrow()?;
        if sheet::field(&d, 0)? != sheet::domain::DISC || d[8] != 7 {
            return Err(BAD);
        }
        let mint = sheet::field(&d, sheet::domain::MINT)?;
        token::amount(wallet, &mint, &owner, true)?;
        let mid_bytes = mid.to_le_bytes();
        let reg = registry.to_le_bytes();
        let zero = 0u16.to_le_bytes();
        let root = derive(&CLEARING, &[b"margin", owner.as_ref(), &reg]);
        let position = derive(&CLEARING, &[b"iso", &root, &mid_bytes, &zero]);
        let lane = derive(&CLEARING, &[b"maker_cap", &reg, &mid_bytes, &zero]);
        let residual = derive(
            &CLEARING,
            &[
                b"trader_residual",
                domain.address().as_ref(),
                owner.as_ref(),
                &zero,
            ],
        );
        let sheet = [
            root,
            position,
            lane,
            residual,
            derive(&CLEARING, &[b"risk_snap", &zero, &mid_bytes]),
            derive(&CLEARING, &[b"mstate", &mid_bytes]),
        ];
        return write(
            config,
            &State {
                magic: *b"PLP2",
                seq: 1,
                operator: actor.address().to_bytes(),
                mint,
                wallet: wallet.address().to_bytes(),
                domain: domain.address().to_bytes(),
                market: derive(&CLEARING, &[b"market", &mid_bytes]),
                mid,
                registry,
                sheet,
                book_hash,
                producer,
                threshold,
                wait,
                slip,
                fee,
                cap,
                idle: 0,
                closed: false,
                winding: false,
                members: [Member::default(); MEMBERS],
                legacy_owners: [[0; 32]; MEMBERS],
                legacy_shares: [0; MEMBERS],
                recovered: 0,
                origin: config.address().to_bytes(),
                successor: [0; 32],
                buffer,
                paused_slot: 0,
                quote_ttl,
                loaned_signer: false,
            },
        );
    }
    let mut s: Box<State> = Box::new(read(config, id, POOL_BYTES, b"PLP2")?);
    if matches!(action, Action::Publish) {
        if s.closed
            || s.successor != [0; 32]
            || s.paused_slot != 0
            || rest.len() != 6
            || rest[0].address().to_bytes() != s.sheet[4]
            || rest[1].address().to_bytes() != s.sheet[5]
            || rest[2].address().to_bytes()
                != derive(
                    &Address::new_from_array(s.producer),
                    &[b"book", owner.as_ref(), &s.sheet[1]],
                )
            || rest[5].address().to_bytes() != s.producer
        {
            return Err(BAD);
        }
        return rivalt_vault_oracle_publisher::publish(id, rest, &[]);
    }
    if expected != s.seq || s.closed {
        return Err(BAD);
    }
    let mut book = Book(s.members);
    let who = actor.address().to_bytes();
    let index = book.0.iter().position(|m| m.owner == who);
    if s.winding && matches!(action, Action::CancelExit | Action::Request { .. }) {
        return Err(BAD);
    }
    match action {
        Action::Subscribe { amount, minimum } => {
            if s.successor != [0; 32] || s.legacy_shares.iter().any(|w| *w != 0) {
                return Err(BAD);
            }
            let [wallet, source, target] = rest else {
                return Err(BAD);
            };
            if wallet.address().to_bytes() != s.wallet
                || amount == 0
                || amount > LIMIT
                || minimum == 0
            {
                return Err(BAD);
            }
            token::amount(wallet, &s.mint, &owner, true)?;
            token::amount(source, &s.mint, actor.address(), false)?;
            let i = index
                .or_else(|| book.0.iter().position(|m| m.owner == [0; 32]))
                .ok_or(BAD)?;
            let m = &mut book.0[i];
            if m.deposit != 0 {
                return Err(BAD);
            }
            token::transfer(source, wallet, actor, target, amount, None)?;
            m.owner = who;
            m.deposit = amount;
            m.min_mint = minimum;
            book.pending()?;
        }
        Action::CancelDeposit => {
            let [wallet, dest, target] = rest else {
                return Err(BAD);
            };
            let m = &mut book.0[index.ok_or(BAD)?];
            if wallet.address().to_bytes() != s.wallet {
                return Err(BAD);
            }
            token::amount(wallet, &s.mint, &owner, true)?;
            token::amount(dest, &s.mint, actor.address(), false)?;
            token::transfer(wallet, dest, authority, target, m.deposit, Some(&seeds))?;
            m.deposit = 0;
            m.min_mint = 0;
        }
        Action::Request { shares } => book.request(
            index.ok_or(BAD)?,
            shares,
            Clock::get()?.slot,
            s.threshold,
            s.wait,
        )?,
        Action::CancelExit => {
            let m = &mut book.0[index.ok_or(BAD)?];
            if m.exit == 0 {
                return Err(BAD);
            }
            m.exit = 0;
            m.deadline = 0;
            m.early = 0;
        }
        Action::Settle { retiring } => checkpoint(
            &mut s, &mut book, id, actor, config, authority, rest, &seeds, retiring,
        )?,
        Action::Rotate { registry } => successor::rotate(
            id, &mut s, &mut book, config, actor, authority, rest, &seeds, registry,
        )?,
        Action::Pause { on } => {
            let v = sheet::read(&s, &owner, rest)?;
            if on {
                if s.paused_slot != 0
                    || (actor.address().to_bytes() != s.operator
                        && !(book.eligible(Clock::get()?.slot)?
                            && maker::shortfall(&s, &book, &v)?))
                {
                    return Err(BAD);
                }
                s.paused_slot = Clock::get()?.slot;
            } else {
                if actor.address().to_bytes() != s.operator
                    || s.paused_slot == 0
                    || s.winding
                    || s.successor != [0; 32]
                    || s.legacy_shares.iter().any(|w| *w != 0)
                    || book.queued()? > 0
                {
                    return Err(BAD);
                }
                s.paused_slot = 0;
            }
        }
        Action::ParkClaims => {
            let v = sheet::read(&s, &owner, rest)?;
            let historical_claim = v.flat_credit && v.lane_active == 2;
            let retained_fraction = v.clean && v.owner_residual > 0 && v.lane_active == 0;
            if !(historical_claim || retained_fraction)
                || v.root_cash != 0
                || v.lane_cash != 0
                || book.supply()? == 0
                || book.queued()? == 0
                || s.legacy_shares.iter().any(|n| *n != 0)
            {
                return Err(BAD);
            }
            s.legacy_owners = book.0.map(|m| m.owner);
            s.legacy_shares = book.0.map(|m| m.shares);
            s.winding = false;
        }
        Action::FinishRecovery => {
            let v = sheet::read(&s, &owner, rest)?;
            if s.legacy_shares.iter().all(|n| *n == 0)
                || s.recovered != 0
                || !v.clean
                || v.lane_active != 0
                || v.funded != i128::from(s.idle) * sheet::UNIT
            {
                return Err(BAD);
            }
            s.legacy_shares = [0; MEMBERS];
            s.legacy_owners = [[0; 32]; MEMBERS];
            s.closed = book.supply()? == 0 && book.pending()? == 0;
        }
        Action::PayRecovery => {
            let [wallet, others @ ..] = rest else {
                return Err(BAD);
            };
            if s.recovered == 0 || wallet.address().to_bytes() != s.wallet {
                return Err(BAD);
            }
            token::amount(wallet, &s.mint, &owner, true)?;
            let den = u128::from(s.legacy_shares.iter().sum::<u64>());
            if den == 0 {
                return Err(BAD);
            }
            let rights = s
                .legacy_shares
                .map(|w| u128::from(w) * u128::from(s.recovered));
            fund_escrow(
                id,
                actor,
                config,
                authority,
                wallet,
                others,
                &seeds,
                &s,
                s.legacy_owners,
                rights,
                den,
                s.recovered,
            )?;
            s.recovered = 0;
        }
        Action::Maker { data } => {
            maker::operate(id, &mut s, &book, actor, authority, rest, &seeds, &data)?
        }
        Action::BeginUnwind => {
            maker::begin(id, &mut s, &book, actor, config, authority, rest, &seeds)?
        }
        Action::EndUnwind => {
            if !s.loaned_signer {
                return Err(BAD);
            }
            maker::end(&mut s, authority, rest, &seeds)?;
            s.loaned_signer = false;
        }
        _ => return Err(BAD),
    }
    for m in &mut book.0 {
        if m.shares == 0 && m.deposit == 0 && m.exit == 0 {
            *m = Member::default();
        }
    }
    s.members = book.0;
    s.seq = s.seq.checked_add(1).ok_or(BAD)?;
    write(config, &*s)
}

#[inline(never)]
fn tail_action(
    id: &Address,
    actor: &AccountView,
    record: &mut AccountView,
    auth: &AccountView,
    inputs: &mut [AccountView],
    expected: u64,
    action: Action,
) -> Result<()> {
    let mut t: Tail = read(record, id, TAIL_BYTES, b"PLT1")?;
    let (authority, b) =
        Address::find_program_address(&[b"pl-tail", record.address().as_ref()], id);
    if expected != t.seq || auth.address() != &authority {
        return Err(BAD);
    }
    let who = t.owners.iter().position(|k| k == actor.address().as_ref());
    match action {
        Action::AssignTail {
            recipient,
            numerator,
        } => {
            let i = who.ok_or(BAD)?;
            let j = t.owners.iter().position(|k| k == &recipient).ok_or(BAD)?;
            if recipient == [0; 32] || i == j || !inputs.is_empty() {
                return Err(BAD);
            }
            (t.rights[i], t.rights[j]) =
                rivalt_vault_common::rights::transfer(t.rights[i], t.rights[j], numerator)
                    .ok_or(BAD)?;
        }
        Action::CollectTail { amount } => {
            let [wallet, dest, target] = inputs else {
                return Err(BAD);
            };
            if wallet.address().to_bytes() != t.wallet {
                return Err(BAD);
            }
            let i = who.ok_or(BAD)?;
            let debit = u128::from(amount).checked_mul(t.denominator).ok_or(BAD)?;
            if debit > t.rights[i] {
                return Err(BAD);
            }
            token::amount(wallet, &t.mint, &authority, true)?;
            token::amount(dest, &t.mint, actor.address(), false)?;
            let bump = [b];
            let seeds = [
                Seed::from(b"pl-tail".as_slice()),
                Seed::from(record.address().as_ref()),
                Seed::from(&bump[..]),
            ];
            token::transfer(wallet, dest, auth, target, amount, Some(&seeds))?;
            t.rights[i] -= debit;
        }
        Action::CloseTail => {
            let [refund, wallet, program, remainder_accounts @ ..] = inputs else {
                return Err(BAD);
            };
            if t.rights.iter().any(|x| *x != 0)
                || refund.address().to_bytes() != t.refund
                || !refund.is_writable()
            {
                return Err(BAD);
            }
            if wallet.address().to_bytes() != t.wallet {
                return Err(BAD);
            }
            let bump = [b];
            let seeds = [
                Seed::from(b"pl-tail".as_slice()),
                Seed::from(record.address().as_ref()),
                Seed::from(&bump[..]),
            ];
            let surplus = token::amount(wallet, &t.mint, &authority, true)?;
            match remainder_accounts {
                [] if surplus == 0 => (),
                [pool, treasury] if pool.address().to_bytes() == t.pool => {
                    let state: Box<State> = read(pool, id, POOL_BYTES, b"PLP2")?;
                    let (pool_owner, _) =
                        Address::find_program_address(&[b"pl-owner", pool.address().as_ref()], id);
                    if treasury.address().to_bytes() != state.wallet || t.mint != state.mint {
                        return Err(BAD);
                    }
                    token::amount(treasury, &t.mint, &pool_owner, true)?;
                    // Keep an unsolicited balance in the pool's unaccounted treasury surplus.
                    if surplus > 0 {
                        token::transfer(wallet, treasury, auth, program, surplus, Some(&seeds))?;
                    }
                }
                _ => return Err(BAD),
            }
            token::close(wallet, refund, auth, program, &seeds)?;
            refund.set_lamports(
                refund
                    .lamports()
                    .checked_add(record.lamports())
                    .ok_or(BAD)?,
            );
            record.set_lamports(0);
            return record.close();
        }
        _ => return Err(BAD),
    }
    t.seq = t.seq.checked_add(1).ok_or(BAD)?;
    write(record, &t)
}

#[inline(never)]
fn checkpoint(
    s: &mut State,
    book: &mut Book,
    id: &Address,
    actor: &AccountView,
    config: &AccountView,
    authority: &AccountView,
    rest: &mut [AccountView],
    seeds: &[Seed],
    retiring: bool,
) -> Result<()> {
    let owner = authority.address();

    if rest.len() < 7 {
        return Err(BAD);
    }
    let (finance, tail) = rest.split_at_mut(6);
    let [wallet, others @ ..] = tail else {
        return Err(BAD);
    };
    let v = sheet::read(s, owner, finance)?;
    let parked = s.legacy_shares.iter().any(|w| *w != 0);
    let clean = v.clean && v.funded % sheet::UNIT == 0;
    let face = v.funded.checked_add(v.claims).ok_or(BAD)?;
    let open = v.safe_open_exit && book.queued()? > 0 && face % sheet::UNIT == 0;
    if wallet.address().to_bytes() != s.wallet
        || token::amount(wallet, &s.mint, owner, true)? < s.idle + book.pending()? + s.recovered
        || (!parked && !clean && !open)
        || (parked && (v.q != 0 || v.lane_active == 1))
        || (retiring && v.lane_active == 1)
    {
        return Err(BAD);
    }
    let nav = if parked {
        s.idle
    } else {
        u64::try_from(face / sheet::UNIT).map_err(|_| BAD)?
    };
    let mut eligible = book.clone();
    // Pending subscriptions cannot enter an open-loss checkpoint or buy old unpaid credits.
    if parked || open {
        for p in &mut eligible.0 {
            p.deposit = 0;
            p.min_mint = 0;
        }
    }
    let mut batch = epoch::settle(&eligible, nav, s.idle, retiring)?;
    if parked || open {
        for (p, old) in batch.book.0.iter_mut().zip(book.0) {
            p.deposit = old.deposit;
            p.min_mint = old.min_mint;
        }
    }
    if retiring && book.pending()? != 0 {
        return Err(BAD);
    }
    if batch.reserve > 0 {
        fund_escrow(
            id,
            actor,
            config,
            authority,
            wallet,
            others,
            seeds,
            s,
            book.0.map(|m| m.owner),
            batch.rights,
            batch.denominator,
            batch.reserve,
        )?;
    } else if !others.is_empty() {
        return Err(BAD);
    }
    s.idle = s.idle - batch.reserve + batch.subscriptions;
    *book = batch.book;
    s.closed = retiring && !parked;
    s.winding = false;
    Ok(())
}

#[inline(never)]
fn fund_escrow(
    id: &Address,
    actor: &AccountView,
    config: &AccountView,
    authority: &AccountView,
    wallet: &AccountView,
    others: &mut [AccountView],
    seeds: &[Seed],
    s: &State,
    owners: [Key; MEMBERS],
    rights: [u128; MEMBERS],
    denominator: u128,
    reserve: u64,
) -> Result<()> {
    let [record, res_auth, res_wallet, target] = others else {
        return Err(BAD);
    };
    blank(record, id, TAIL_BYTES)?;
    if res_auth.address().to_bytes() != derive(id, &[b"pl-tail", record.address().as_ref()]) {
        return Err(BAD);
    }
    token::amount(res_wallet, &s.mint, res_auth.address(), true)?;
    token::transfer(wallet, res_wallet, authority, target, reserve, Some(seeds))?;
    write(
        record,
        &Tail {
            magic: *b"PLT1",
            seq: 0,
            pool: config.address().to_bytes(),
            mint: s.mint,
            wallet: res_wallet.address().to_bytes(),
            refund: actor.address().to_bytes(),
            denominator: denominator,
            owners: owners,
            rights: rights,
        },
    )?;
    Ok(())
}
