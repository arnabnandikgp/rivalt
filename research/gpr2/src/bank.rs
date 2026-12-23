//! SBF experiment, one verified event per fresh synthetic market. State types are
//! distinguished by exact length and tag. No initialize, import or resize opcode.
//! The test bank loads the frozen price, positions, token vault and shard census.
//! Neither the keeper nor the transaction supplies a deficit, ratio or owner.
use crate::{denominator, pro_rata};
use borsh::{BorshDeserialize, BorshSerialize};
use core_math::{
    default::{MarketPolicy, SettlementStatus},
    risk::{portfolio_funded, FundedContribution, Snapshot},
    settlement::route_fee,
    takeover::{value_funded, Receiver},
    Position, SCALE,
};
use rivalt_v03_core as core_math;
use solana_account_info::AccountInfo;
use solana_program_entrypoint::entrypoint;
use solana_program_error::ProgramError;
use solana_program_pack::Pack;
use solana_pubkey::Pubkey;
use spl_token_interface::state::Account as Token;

entrypoint!(process);
type R<T> = Result<T, ProgramError>;
type Key = [u8; 32];
const PARTS: usize = 4;
const NORMAL: u8 = 0;
const CAPTURE: u8 = 1;
const SEALED: u8 = 2;
const LIVE: u8 = 3;
const RAW: u8 = 0;
const SEEN: u8 = 1;
const CURRENT: u8 = 2;

fn check(ok: bool, n: u32) -> R<()> {
    if ok {
        Ok(())
    } else {
        Err(ProgramError::Custom(n))
    }
}
fn math<T>(r: core_math::Result<T>) -> R<T> {
    r.map_err(|_| ProgramError::Custom(71))
}
fn read<T: BorshDeserialize>(pid: &Pubkey, a: &AccountInfo, tag: u8) -> R<T> {
    check(a.owner == pid, 1)?;
    let bytes = a.try_borrow_data()?;
    check(bytes.first() == Some(&tag), 2)?;
    T::try_from_slice(&bytes[1..]).map_err(|_| ProgramError::InvalidAccountData)
}
fn save<T: BorshSerialize>(a: &AccountInfo, x: &T) -> R<()> {
    check(a.is_writable, 3)?;
    x.serialize(&mut &mut a.try_borrow_mut_data()?[1..])
        .map_err(|_| ProgramError::InvalidAccountData)
}

#[derive(BorshDeserialize, BorshSerialize)]
struct Market {
    phase: u8,
    strategy: u8, // 0 full, 1 skip positive flats, 2 also certify open gains
    vault: Key,
    receiver: Key,
    parts: [Key; PARTS],
    price: i128,
    index: i128,
    pool: i128,
    debt: i128,
    face: i128,
    reserve: i128,
    left: i128,
    allocated: i128,
    dust: i128,
    stale: u64,
}
impl Market {
    fn covered(&self) -> bool {
        self.index == 0 && (99 * SCALE..=101 * SCALE).contains(&self.price)
    }
    fn snap(&self) -> Snapshot {
        Snapshot {
            price: self.price,
            index: self.index,
            maintenance_bps: 500,
            initial_bps: 1000,
        }
    }
    fn award(&self, base: i128) -> R<i128> {
        pro_rata(base as u128, self.reserve as u128, self.face as u128)
            .map(|x| x as i128)
            .ok_or(ProgramError::Custom(4))
    }
}
#[derive(BorshDeserialize, BorshSerialize)]
struct Part {
    todo: i64, // signed deltas may arrive on a different stripe from the source
    collected: i128,
    bad: i128,
    open: u64,
    gross: i128,
    fees: i128,
    band: i64,
}

#[derive(BorshDeserialize, BorshSerialize)]
struct Source {
    market: Key,
    owner: Key,
    wallet: Key,
    part: u8,
    stage: u8,
    reserved: u64,
    cash: i128,
    q: i128,
    basis: i128,
    j: i128,
    t: i128,
    h: i128,
    free: i128,
    locked: i128,
    w: i128,
    tick: i128,
}
impl Source {
    fn pos(&self) -> Position {
        Position {
            q: self.q,
            basis: self.basis,
            checkpoint: self.j,
            trading: self.t,
            funding: self.h,
        }
    }
    fn set(&mut self, p: Position) {
        self.q = p.q;
        self.basis = p.basis;
        self.j = p.checkpoint;
        self.t = p.trading;
        self.h = p.funding;
    }
    // Counts depend only on the source's stored coefficients. A changing mark
    // never silently removes a member. Both signs share a conservative corridor.
    fn counts(&self, m: &Market) -> (i64, i64) {
        if m.strategy == 0 {
            return (1, 0);
        }
        if self.reserved == 0 && self.q == 0 && self.t >= 0 && self.h >= 0 {
            return (0, 0);
        }
        if m.strategy == 2
            && self.q != 0
            && self.reserved == 0
            && self.t == 0
            && self.h == 0
            && self.j == 0
            && self.cash >= self.q.abs() * 12 * SCALE
            && self.basis <= self.q * (100 - self.q.signum()) * SCALE
        {
            return (0, 1);
        }
        (1, 0)
    }
    fn liable(&self, m: &Market) -> bool {
        let (required, band) = self.counts(m);
        required > 0 || (band > 0 && !m.covered())
    }
    fn reindex(&mut self, adjusted: i128) -> R<()> {
        if self.q == 0 {
            self.w = 0;
            self.tick = 0;
            return Ok(());
        }
        let mut r = math(FundedContribution::from_funded(self.pos(), self.cash))?;
        r.w -= adjusted;
        self.w = r.w;
        self.tick = math(r.tick(SCALE))?.0;
        Ok(())
    }
    fn authorize(&self, a: &AccountInfo) -> R<()> {
        check(a.is_signer && a.key.to_bytes() == self.owner, 5)
    }
}
#[derive(BorshDeserialize, BorshSerialize)]
struct Wallet {
    market: Key,
    owner: Key,
    unlocked: i128,
    credited: i128,
    withdrawn: i128,
}

fn source(pid: &Pubkey, book: &AccountInfo, a: &AccountInfo) -> R<Source> {
    let r: Source = read(pid, a, 3)?;
    check(
        r.market == book.key.to_bytes() && usize::from(r.part) < PARTS,
        6,
    )?;
    math(r.pos().validate())?;
    Ok(r)
}
fn part(pid: &Pubkey, m: &Market, a: &AccountInfo, i: u8) -> R<Part> {
    check(m.parts.get(usize::from(i)) == Some(&a.key.to_bytes()), 7)?;
    read(pid, a, 2)
}
// On ordinary trades all participant deltas share the *existing* fee stripe.
// No unsigned local decrement. Freeze checks the canonical global sum once.
fn post(
    pid: &Pubkey,
    m: &Market,
    a: &AccountInfo,
    rows: [&Source; 2],
    was: ((i64, i64), (i64, i64)),
    fee: i128,
) -> R<()> {
    let mut p = part(pid, m, a, rows[0].part)?;
    if m.phase == NORMAL {
        let (l, r) = (rows[0].counts(m), rows[1].counts(m));
        p.todo += l.0 + r.0 - was.0 .0 - was.1 .0;
        p.band += l.1 + r.1 - was.0 .1 - was.1 .1;
    }
    p.fees += fee;
    save(a, &p)
}

#[inline(never)]
fn take(pid: &Pubkey, book: &AccountInfo, m: &mut Market, acc: &[AccountInfo]) -> R<()> {
    let [a, b, x] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(
        m.phase == NORMAL && a.key != b.key && b.key.to_bytes() == m.receiver,
        9,
    )?;
    let mut d = source(pid, book, a)?;
    let mut r = source(pid, book, b)?;
    check(
        d.reserved == 0 && r.q == 0 && r.t == 0 && r.h == 0 && r.reserved == 0,
        10,
    )?;
    let before = (d.counts(m), r.counts(m));
    let normal = MarketPolicy {
        market: 1,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let evidence = math(normal.observe_isolated_funded(d.cash, d.pos(), m.snap()))?;
    let recv = Receiver {
        position: r.pos(),
        committed_cash: r.cash / SCALE,
        reserved_cash: 0,
        max_base: 1,
        reserved_base: 0,
        stress_atoms: 1,
    };
    let v = math(value_funded(
        1,
        m.snap(),
        d.pos(),
        d.cash,
        0,
        recv,
        r.cash % SCALE,
    ))?;
    let plan = math(v.allocate(evidence.policy, m.pool, 0))?;
    check(
        plan.required_insurance_units == evidence.deficit
            && plan.trader_residual.credit_atoms == 0
            && plan.trader_residual.retained_units == 0
            && plan.pool_units == m.pool + d.cash,
        11,
    )?;
    // Debt remains signed, flat and discoverable until impairment; no write-off here.
    d.set(plan.trader_flat);
    d.cash = 0;
    r.set(v.receiver_after);
    d.reindex(0)?;
    r.reindex(0)?;
    post(pid, m, x, [&d, &r], before, 0)?;
    m.pool = plan.pool_units;
    m.phase = CAPTURE;
    save(a, &d)?;
    save(b, &r)?;
    save(book, m)
}

#[inline(never)]
fn scan(pid: &Pubkey, book: &AccountInfo, m: &Market, acc: &[AccountInfo]) -> R<()> {
    let [shard, rows @ ..] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(m.phase == CAPTURE && !rows.is_empty(), 12)?;
    let mut p: Part = read(pid, shard, 2)?;
    for a in rows {
        let mut r = source(pid, book, a)?;
        check(shard.key.to_bytes() == m.parts[usize::from(r.part)], 7)?;
        check(r.stage == RAW && r.liable(m) && r.reserved == 0, 13)?;
        let pos = math(r.pos().prepare(m.price, m.index))?;
        let realized = pos.trading + pos.funding;
        let paid = r.cash.min((-realized).max(0));
        // Reject a fractional debit against ordinary free cash in this pilot.
        check(paid % SCALE == 0, 14)?;
        let net = realized + paid;
        let open = math(pos.open(m.price))?;
        let bad = (-(net + open)).max(0);
        check(bad == 0 || pos.q == 0, 15)?;
        check(r.q == 0 || net <= 0, 27)?;
        r.free = net.max(0);
        r.locked = (open + net.min(0)).max(0);
        r.cash -= paid;
        r.set(Position {
            q: pos.q,
            basis: pos.q * m.price,
            checkpoint: pos.q * m.index,
            trading: -bad,
            funding: 0,
        });
        // This one-event fixture requires continuity even at zero recovery.
        if r.q != 0 {
            let current = math(portfolio_funded(r.cash, 0, &[(1, r.pos(), m.snap())]))?;
            check(current.surplus_bps > 0, 29)?;
        }
        r.stage = SEEN;
        p.todo = p.todo.checked_sub(1).ok_or(ProgramError::Custom(16))?;
        p.collected += paid;
        p.bad += bad;
        p.open += u64::from(r.q != 0);
        if m.strategy == 0 {
            p.gross += r.free + r.locked;
        }
        save(a, &r)?;
    }
    save(shard, &p)
}

#[inline(never)]
fn seal(pid: &Pubkey, book: &AccountInfo, m: &mut Market, acc: &[AccountInfo]) -> R<()> {
    check(m.phase == CAPTURE && acc.len() == PARTS, 17)?;
    let mut face = 0;
    let mut remaining = 0i128;
    for (i, a) in acc.iter().enumerate() {
        let p = part(pid, m, a, i as u8)?;
        remaining += i128::from(p.todo);
        if !m.covered() {
            remaining += i128::from(p.band);
        }
        m.pool += p.collected;
        m.debt += p.bad;
        m.stale += p.open;
        face += p.gross;
    }
    check(remaining == 0, 18)?;
    // One normalized slice in this bank. Prior journal X is zero by construction.
    let g = denominator(m.pool, m.debt, 0, 0).ok_or(ProgramError::Custom(19))?;
    check(m.debt > 0 && (m.strategy != 0 || face == g), 20)?;
    m.face = g;
    m.left = g;
    m.reserve = m.pool;
    m.pool = 0;
    m.phase = if m.stale == 0 { LIVE } else { SEALED };
    // Old partition collections and raw debt now have no spend authority.
    save(book, m)
}

fn unlock(pid: &Pubkey, m: &mut Market, r: &mut Source, w: &AccountInfo, released: i128) -> R<()> {
    let mut owner: Wallet = read(pid, w, 4)?;
    check(
        w.key.to_bytes() == r.wallet && owner.market == r.market && owner.owner == r.owner,
        21,
    )?;
    check(released > 0 && m.left >= released, 22)?;
    owner.unlocked += released;
    let earned = m.award(owner.unlocked)?;
    m.allocated += earned - owner.credited;
    owner.credited = earned;
    m.left -= released;
    check(m.allocated <= m.reserve, 23)?;
    if m.left == 0 {
        m.dust = m.reserve - m.allocated;
    }
    save(w, &owner)
}

#[inline(never)]
fn refresh(pid: &Pubkey, book: &AccountInfo, m: &mut Market, acc: &[AccountInfo]) -> R<()> {
    check(
        m.phase >= SEALED && !acc.is_empty() && acc.len().is_multiple_of(2),
        24,
    )?;
    for pair in acc.chunks_exact(2) {
        let a = &pair[0];
        let mut r = source(pid, book, a)?;
        let late = r.stage == RAW;
        if late {
            check(!r.liable(m), 25)?;
            r.free = r.t + r.h;
            if r.q != 0 {
                // Reconstruct only the historical slice at its original cutoff.
                r.locked = math(r.pos().open(m.price))?;
                check(r.locked >= 0 && r.free == 0 && m.covered(), 43)?;
                r.basis = r.q * m.price;
            }
        } else {
            check(r.stage == SEEN, 26)?;
        }
        r.t = 0;
        r.h = 0; // debt already written off; positive flat face moves only once
        if r.free > 0 {
            let face = r.free;
            // Only unencumbered flat scope in this bank. No conversion of
            // an active scope's free gain into withdrawable capital.
            check(r.q == 0, 27)?;
            unlock(pid, m, &mut r, &pair[1], face)?;
            r.free = 0;
        }
        if r.q != 0 {
            if !late {
                m.stale = m.stale.checked_sub(1).ok_or(ProgramError::Custom(28))?;
            }
            let award = m.award(r.locked)?;
            r.reindex(award)?;
            let h = math(portfolio_funded(r.cash, 0, &[(1, r.pos(), m.snap())]))?;
            check(h.surplus_bps + award * 10_000 > 0, 29)?;
        }
        r.stage = CURRENT;
        save(a, &r)?;
    }
    if m.stale == 0 {
        m.phase = LIVE;
    }
    save(book, m)
}

// Ordinary data mutation used to exercise a cure between scan and seal.
// Only the same owner can transfer free collateral between flat accounts.
fn move_one(pid: &Pubkey, book: &AccountInfo, m: &Market, acc: &[AccountInfo]) -> R<()> {
    let [a, b, auth] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(m.phase == NORMAL && a.key != b.key, 30)?;
    let mut from = source(pid, book, a)?;
    let mut to = source(pid, book, b)?;
    from.authorize(auth)?;
    to.authorize(auth)?;
    check(
        from.q == 0 && from.t == 0 && from.h == 0 && from.reserved == 0 && from.cash >= SCALE,
        31,
    )?;
    let prior = to.counts(m);
    from.cash -= SCALE;
    to.cash += SCALE;
    check(prior == to.counts(m), 44)?;
    save(a, &from)?;
    save(b, &to)
}

// One ordinary matched trade at the laboratory mark. At LIVE only fully
// refreshed rows can trade. Locked positions must exactly close against
// their consenting opposite, and the payout is still a separate instruction.
#[inline(never)]
fn trade(
    pid: &Pubkey,
    book: &AccountInfo,
    m: &mut Market,
    acc: &[AccountInfo],
    delta: i128,
    close: bool,
) -> R<()> {
    let [a, b, x, auth_a, auth_b, extra @ ..] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(a.key != b.key && (m.phase == NORMAL || m.phase == LIVE), 32)?;
    let mut l = source(pid, book, a)?;
    let mut r = source(pid, book, b)?;
    l.authorize(auth_a)?;
    r.authorize(auth_b)?;
    let prior = (l.counts(m), r.counts(m));
    let stage = if m.phase == NORMAL { RAW } else { CURRENT };
    check(
        l.stage == stage && r.stage == stage && r.locked == 0 && l.reserved == 0 && r.reserved == 0,
        33,
    )?;
    if close {
        check(
            extra.len() == 1 && m.phase == LIVE && l.q == -delta && r.q == delta && l.locked > 0,
            34,
        )?;
    } else {
        check(
            extra.is_empty() && l.locked == 0 && l.q == 0 && r.q == 0,
            35,
        )?;
    }
    let (lp, rp) = math(core_math::matched_fill(
        l.pos(),
        r.pos(),
        delta,
        m.price,
        m.index,
    ))?;
    let fee = math(route_fee(delta.abs() * m.price))? * SCALE;
    l.cash -= fee;
    l.set(lp);
    r.set(rp);
    for row in [&mut l, &mut r] {
        let h = math(portfolio_funded(row.cash, 0, &[(1, row.pos(), m.snap())]))?;
        check(h.eligible >= h.initial_atoms * SCALE, 36)?;
        row.reindex(0)?;
    }
    if close {
        let face = l.locked;
        check(l.t == 0 && l.h == 0, 37)?;
        unlock(pid, m, &mut l, &extra[0], face)?;
        l.locked = 0;
        save(book, m)?;
    }
    post(pid, m, x, [&l, &r], prior, fee)?;
    save(a, &l)?;
    save(b, &r)
}

// A scoped claim payout directly to the claimant's test SPL account.
// No instruction can withdraw position principal, move dust, or reuse a reserve.
fn withdraw(pid: &Pubkey, book: &AccountInfo, m: &Market, acc: &[AccountInfo]) -> R<()> {
    let [w, owner, vault, dst, authority, token] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    let mut o: Wallet = read(pid, w, 4)?;
    check(
        m.phase == LIVE
            && owner.is_signer
            && owner.key.to_bytes() == o.owner
            && o.market == book.key.to_bytes(),
        38,
    )?;
    check(
        vault.key.to_bytes() == m.vault
            && token.key == &spl_token_interface::id()
            && dst.owner == token.key
            && vault.owner == token.key
            && dst.key != vault.key,
        39,
    )?;
    let recipient = Token::unpack(&dst.try_borrow_data()?)?;
    let custody = Token::unpack(&vault.try_borrow_data()?)?;
    let (key, bump) = Pubkey::find_program_address(&[b"reserve", book.key.as_ref()], pid);
    check(
        recipient.owner == *owner.key
            && recipient.mint == custody.mint
            && key == *authority.key
            && custody.owner == key,
        40,
    )?;
    let atoms =
        u64::try_from((o.credited - o.withdrawn) / SCALE).map_err(|_| ProgramError::Custom(41))?;
    check(atoms > 0, 42)?;
    o.withdrawn += i128::from(atoms) * SCALE;
    save(w, &o)?;
    let ix = spl_token_interface::instruction::transfer(
        token.key,
        vault.key,
        dst.key,
        authority.key,
        &[],
        atoms,
    )?;
    solana_cpi::invoke_signed(
        &ix,
        &[vault.clone(), dst.clone(), authority.clone(), token.clone()],
        &[&[b"reserve", book.key.as_ref(), &[bump]]],
    )
}

fn process(pid: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> R<()> {
    let [book, acc @ ..] = accounts else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    let mut m: Market = read(pid, book, 1)?;
    match data {
        [1] => take(pid, book, &mut m, acc),
        [2] => scan(pid, book, &m, acc),
        [3] => seal(pid, book, &mut m, acc),
        [4] => refresh(pid, book, &mut m, acc),
        [5] => move_one(pid, book, &m, acc),
        [6] => withdraw(pid, book, &m, acc),
        [op @ (7 | 8), dir @ (0 | 1), expected] if *expected == m.phase => trade(
            pid,
            book,
            &mut m,
            acc,
            if *dir == 1 { 1 } else { -1 },
            *op == 8,
        ),
        _ => Err(ProgramError::InvalidInstructionData),
    }
}
