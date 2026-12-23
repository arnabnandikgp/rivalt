//! Small closed book for testing the insurance boundary. All genesis balances,
//! roles and the original trade are bank fixtures. There is no initializer.
//! Executable solely on a local test bank. Neither CPI signs for a user.
use crate::{Right, Terms};
use borsh::{BorshDeserialize, BorshSerialize};
use rivalt_gpr2_lab::denominator;
use rivalt_v03_core::{
    adl::full_pair,
    default::{MarketPolicy, SettlementStatus},
    matched_fill,
    resolution::{DrawBudget, InsuranceBalances},
    risk::{portfolio_funded, Snapshot},
    settlement::{classify_fee, route_fee},
    takeover::{value, Receiver},
    Position, SCALE as U,
};
use solana_account_info::AccountInfo;
use solana_program_entrypoint::entrypoint;
use solana_program_error::ProgramError;
use solana_program_pack::Pack;
use solana_pubkey::Pubkey;
use spl_token_interface::state::Account as Token;

entrypoint!(process);
type Result<T> = core::result::Result<T, ProgramError>;
const P: i128 = 100 * U;
fn check(ok: bool, id: u32) -> Result<()> {
    if ok {
        Ok(())
    } else {
        Err(ProgramError::Custom(id))
    }
}
fn math<T>(x: rivalt_v03_core::Result<T>) -> Result<T> {
    x.map_err(|_| ProgramError::Custom(80))
}
fn mark() -> Snapshot {
    Snapshot {
        price: P,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}
// Every non-distressed position starts with 1,000 atoms. At the fixed
// checkpoint price all post-rebase trades have exactly zero PnL.
fn position(q: i128) -> Position {
    Position {
        q,
        basis: P * q,
        ..Position::default()
    }
}

#[derive(BorshDeserialize, BorshSerialize)]
struct Book {
    fund: [u8; 32],
    vault: [u8; 32],
    owner: [u8; 32],
    receiver: [u8; 32],
    phase: i128,
    sequence: i128,
    loss: i128,
    cash: i128,
    cap: i128,
    prior_epoch: i128,
    gross_drawn: i128,
    epoch: i128,
    funded: i128,
    refund: i128,
    debtor_q: i128,
    owner_q: i128,
    receiver_q: i128,
    hedge_q: i128,
    available: i128,
    debt: i128,
    net_draw: i128,
    gross: i128,
    reserve: i128,
    writeoff: i128,
    impairment: i128,
    fees: i128,
    right: Right,
    counters: [u64; 4],
    carry: u8,
    protocol: u64,
}
impl Book {
    // Four preloaded fee balances in the closed book. The actual unified
    // program authenticates four separate counter PDAs on every spend.
    fn fold(&self) -> Result<(i128, i128, u8)> {
        math(classify_fee(
            self.counters.iter().copied().map(i128::from).sum(),
            self.carry,
        ))
    }
    fn sweep(&mut self, tokens: u64, custody: u64) -> Result<(u64, u64)> {
        let (atoms, other, carry) = self.fold()?;
        check(
            self.phase == 0
                && atoms > 0
                && i128::from(tokens) >= self.funded
                && i128::from(custody) >= atoms + other + 3000 + self.cash,
            22,
        )?;
        self.counters = [0; 4];
        self.carry = carry;
        self.protocol += other as u64;
        self.funded += atoms;
        Ok((0, atoms as u64))
    }
    fn terms(&self) -> Terms {
        Terms {
            open: self.loss as u128,
            free: 0,
            reserve: self.reserve as u128,
            gross: self.gross as u128,
        }
    }
    fn check_exposure(&self) -> Result<()> {
        check(
            self.debtor_q + self.owner_q + self.receiver_q + self.hedge_q == 0,
            2,
        )
    }
    #[inline(never)]
    fn transfer(&mut self, tokens: i128, custody: i128) -> Result<(u64, u64)> {
        check(
            self.phase == 0 && self.receiver_q == 0 && self.available == 0,
            3,
        )?;
        let insurance = InsuranceBalances {
            market: 1,
            custody_shard: 0,
            insurance_tokens: tokens,
            insurance_funded: self.funded,
            custody_tokens: custody,
            available_units: 0,
            refund_units: self.refund,
            budget: DrawBudget {
                funding_epoch: self.prior_epoch as u64,
                limit_atoms: self.cap,
                drawn_atoms: self.gross_drawn,
            },
        };
        let epoch = self.epoch as u64;
        let capacity = math(insurance.drawable_atoms(epoch))?;
        let src = Position {
            basis: self.debtor_q * P + self.loss,
            ..position(self.debtor_q)
        };
        let evidence = math(
            MarketPolicy {
                market: 1,
                epoch: 0,
                revision: 1,
                status: SettlementStatus::Normal,
            }
            .observe_isolated(self.cash, src, mark()),
        )?;
        let receiver = Receiver {
            position: Position::default(),
            committed_cash: 1000,
            reserved_cash: 0,
            max_base: 50,
            reserved_base: 0,
            stress_atoms: 1,
        };
        let v = math(value(1, mark(), src, self.cash, 0, receiver))?;
        let deficit = evidence.deficit;
        let (drawn, after) = if capacity * U >= deficit {
            // Release control. The original winner keeps its open basis.
            let insured = math(v.insure(evidence.policy, insurance, 0, epoch))?;
            self.writeoff = deficit;
            self.phase = 3;
            (insured.drawn, insured.settled)
        } else {
            // A pending fee can avert a permanent impairment. If it could
            // increase drawable coverage, require an actual sweep first.
            let (pending, _, _) = self.fold()?;
            let after_sweep = math(
                InsuranceBalances {
                    insurance_tokens: tokens + pending,
                    insurance_funded: self.funded + pending,
                    ..insurance
                }
                .drawable_atoms(epoch),
            )?;
            check(capacity == after_sweep, 23)?;
            // Both original opposites are known in this closed universe. Refuse
            // the new path if an emergency full pair is financially possible.
            let winner = Position {
                basis: self.owner_q * P - self.loss,
                ..position(self.owner_q)
            };
            for opposite in [winner, position(self.hedge_q)] {
                check(
                    matches!(
                        full_pair(mark(), src, self.cash * U, opposite, 0),
                        Err(rivalt_v03_core::Error::Restricted)
                    ),
                    4,
                )?;
            }
            let receipt = math(v.allocate(evidence.policy, 0, 0))?;
            self.debt = -receipt.trader_flat.trading - receipt.trader_flat.funding;
            check(
                self.debt == deficit && receipt.required_insurance_units == deficit,
                5,
            )?;
            self.phase = 1;
            // Injection follows a verified transfer. It is never margin for
            // the debtor and cannot affect an ADL bankruptcy execution price.
            let collected = InsuranceBalances {
                available_units: receipt.pool_units,
                ..insurance
            };
            if capacity == 0 {
                (collected, collected)
            } else {
                let (_, d, j) = math(collected.reserve(capacity * U, epoch))?;
                check(j.adjustment == capacity * U, 6)?;
                (
                    d,
                    InsuranceBalances {
                        available_units: receipt.pool_units + capacity * U,
                        ..d
                    },
                )
            }
        };
        self.net_draw = (tokens - after.insurance_tokens) * U;
        self.available = after.available_units;
        self.gross_drawn = after.budget.drawn_atoms;
        self.prior_epoch = i128::from(after.budget.funding_epoch);
        self.funded = after.insurance_funded;
        self.refund = after.refund_units;
        self.receiver_q = v.receiver_after.q;
        self.debtor_q = 0;
        self.cash = 0;
        self.check_exposure()?;
        Ok((
            (tokens - drawn.insurance_tokens) as u64,
            (after.insurance_tokens - drawn.insurance_tokens) as u64,
        ))
    }
    fn seal(&mut self) -> Result<()> {
        check(
            self.phase == 1 && self.debtor_q == 0 && self.cash == 0 && self.debt > self.net_draw,
            7,
        )?;
        let g = denominator(self.available, self.debt, self.net_draw, 0)
            .ok_or(ProgramError::Custom(8))?;
        // Independent direct face exists in this tiny book. No injected atom
        // is itself eligible for impairment. The old refund is segregated.
        check(g == self.loss, 9)?;
        self.gross = g;
        self.reserve = self.available;
        self.available = 0;
        self.writeoff = self.debt;
        self.debt = 0;
        self.impairment = g - self.reserve;
        check(self.writeoff == self.net_draw + self.impairment, 10)?;
        self.right = self
            .terms()
            .begin(self.owner_q)
            .ok_or(ProgramError::Custom(11))?;
        self.phase = 2;
        Ok(())
    }
    fn trade(&mut self, delta: i128) -> Result<()> {
        check(
            self.phase == 2 && self.right.lots() == self.owner_q && self.owner_q != 0,
            12,
        )?;
        let (a, b) = math(matched_fill(
            position(self.owner_q),
            position(self.receiver_q),
            delta,
            P,
            0,
        ))?;
        self.fees += math(route_fee(delta.abs() * P))?;
        check(b.q.abs() <= 50, 13)?;
        for (p, cash, stress) in [(a, 1000 - self.fees, 0), (b, 1000, 1)] {
            let h = math(portfolio_funded(cash * U, 0, &[(1, p, mark())]))?;
            check(
                h.eligible >= (h.initial_atoms + stress) * U && p == position(p.q),
                14,
            )?;
        }
        self.right = self
            .right
            .advance(self.terms(), a.q)
            .ok_or(ProgramError::Custom(15))?;
        self.owner_q = a.q;
        self.receiver_q = b.q;
        self.check_exposure()
    }
}

#[inline(never)]
fn pay<'a>(
    pid: &Pubkey,
    book: &AccountInfo<'a>,
    b: &mut Book,
    acc: &[AccountInfo<'a>],
    sweep: bool,
) -> Result<()> {
    let [fund, vault, fund_auth, vault_auth, token] = acc else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(
        *token.key == spl_token_interface::id()
            && fund.owner == token.key
            && vault.owner == token.key
            && fund.key.to_bytes() == b.fund
            && vault.key.to_bytes() == b.vault
            && fund.key != vault.key,
        16,
    )?;
    let accounts = || -> Result<(Token, Token)> {
        Ok((
            Token::unpack(&fund.try_borrow_data()?)?,
            Token::unpack(&vault.try_borrow_data()?)?,
        ))
    };
    let (f, v) = accounts()?;
    check(
        f.mint == v.mint && f.owner == *fund_auth.key && v.owner == *vault_auth.key,
        17,
    )?;
    let (draw, refund) = if sweep {
        b.sweep(f.amount, v.amount)?
    } else {
        b.transfer(f.amount.into(), v.amount.into())?
    };
    for (src, dst, auth, seed, n) in [
        (fund, vault, fund_auth, b"fund".as_slice(), draw),
        (vault, fund, vault_auth, b"custody".as_slice(), refund),
    ] {
        let (key, bump) = Pubkey::find_program_address(&[seed, book.key.as_ref()], pid);
        check(key == *auth.key, 18)?;
        if n != 0 {
            let ix = spl_token_interface::instruction::transfer(
                token.key,
                src.key,
                dst.key,
                auth.key,
                &[],
                n,
            )?;
            solana_cpi::invoke_signed(
                &ix,
                &[src.clone(), dst.clone(), auth.clone(), token.clone()],
                &[&[seed, book.key.as_ref(), &[bump]]],
            )?;
        }
    }
    let (ff, vv) = accounts()?;
    check(
        ff.amount == f.amount - draw + refund && vv.amount == v.amount + draw - refund,
        19,
    )
}
fn process(pid: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> Result<()> {
    let [book, rest @ ..] = accounts else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    check(book.is_writable && book.owner == pid, 1)?;
    let mut b = Book::try_from_slice(&book.try_borrow_data()?)
        .map_err(|_| ProgramError::InvalidAccountData)?;
    b.check_exposure()?;
    match (data, rest) {
        ([1], _) => pay(pid, book, &mut b, rest, false)?,
        ([4], _) => pay(pid, book, &mut b, rest, true)?,
        ([2], []) => b.seal()?,
        ([3, seq, d], [owner, receiver]) => {
            check(
                owner.is_signer
                    && receiver.is_signer
                    && owner.key.to_bytes() == b.owner
                    && receiver.key.to_bytes() == b.receiver,
                20,
            )?;
            check(b.sequence == i128::from(*seq), 21)?;
            b.trade(i128::from(*d as i8))?;
            b.sequence += 1;
        }
        _ => return Err(ProgramError::InvalidInstructionData),
    }
    b.serialize(&mut &mut book.try_borrow_mut_data()?[..])
        .map_err(|_| ProgramError::InvalidAccountData)
}
