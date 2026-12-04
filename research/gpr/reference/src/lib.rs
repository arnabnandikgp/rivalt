//! Exact cutoff oracle. Amounts are rational accounting subatoms inside one custody vault.
//! A frozen book comes from audited market snapshots. It does not authorize trading or liquidation.
pub mod bounded;
pub mod census;
pub mod exposure;
#[cfg(any(test, kani))]
mod stream_budget;

use num_rational::BigRational;
use num_traits::{One, Signed, Zero};
use std::collections::{BTreeMap, BTreeSet};

pub type Amount = BigRational;
type Owners<T> = BTreeMap<String, T>;
type Check<T = ()> = Result<T, &'static str>;

fn whole(n: i64) -> Amount {
    Amount::from_integer(n.into())
}

fn check(ok: bool, message: &'static str) -> Check {
    if ok {
        Ok(())
    } else {
        Err(message)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Leg {
    pub lots: i64,
    pub realized: Amount,
    pub open: Amount,
    pub funding: Amount,
    pub isolated: bool,
}

impl Leg {
    fn signed(&self) -> Amount {
        &self.realized + &self.open + &self.funding
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Market {
    pub mark: Amount,
    pub funding_index: Amount,
    pub maintenance_bps: u16,
    pub available: Amount,
    pub legs: Owners<Leg>,
    pub verified_debtors: BTreeSet<String>,
    /// Already audited v0.3 journal entries, with their operation signs.
    pub prior_adjustments: Vec<Amount>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Snapshot {
    pub vault: Amount,
    pub surplus: Amount,
    pub cash: Owners<Amount>,
    pub markets: BTreeMap<u16, Market>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct Right {
    flat_face: Amount,
    open_face: Amount,
    source_lots: u64,
    closed_lots: u64,
    consumed_face: Amount,
}

impl Right {
    fn face(&self) -> Amount {
        &self.flat_face + &self.open_face
    }

    fn unlocked_face(&self) -> Amount {
        if self.source_lots == 0 {
            return self.flat_face.clone();
        }
        &self.flat_face
            + &self.open_face * Amount::new(self.closed_lots.into(), self.source_lots.into())
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Seal {
    pub gross: Amount,
    pub initial_reserve: Amount,
    pub ratio: Amount,
    remaining: Amount,
    rights: Owners<Right>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Precision {
    Exact,
    /// One internal unit expressed in the input snapshot's currency scale.
    InternalUnit(Amount),
}

impl Precision {
    fn credit(&self, value: Amount) -> Amount {
        match self {
            Self::Exact => value,
            Self::InternalUnit(unit) => (&value / unit).floor() * unit,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
enum Posting {
    WriteOff(String, Amount),
    Impair(String, Amount),
    /// Both the claim and its settlement backing leave Law III together.
    ToMarketDust(Amount),
}

impl Posting {
    fn signed(&self) -> Amount {
        match self {
            Self::WriteOff(_, debt) => -debt,
            Self::Impair(_, loss) => loss.clone(),
            Self::ToMarketDust(_) => Amount::zero(),
        }
    }
}

/// Each instance studies one recovery at immutable market inputs. All other
/// legs remain present in custody, signed claims and portfolio health.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Book {
    state: Snapshot,
    target: u16,
    precision: Precision,
    market_dust: Amount,
    principal: Owners<Amount>,
    postings: Vec<Posting>,
    seal: Option<Seal>,
}

#[derive(Clone, Debug)]
pub enum Step<'a> {
    Collect(&'a str),
    ConvertFlatReceipt(&'a str),
    WriteOff(&'a str),
    Seal,
    Redeem {
        owner: &'a str,
        signer: &'a str,
        face: Amount,
    },
    FundPrincipal {
        owner: &'a str,
        signer: &'a str,
    },
    /// Economic fixture for release of previously locked gain at the fixed
    /// cutoff mark. Both old positions really close the specified integer lots.
    CloseAtCutoff {
        long: &'a str,
        short: &'a str,
        lots: u64,
    },
}

impl Book {
    pub fn from_snapshot(state: Snapshot, target: u16) -> Check<Self> {
        Self::with_precision(state, target, Precision::Exact)
    }

    pub fn with_precision(state: Snapshot, target: u16, precision: Precision) -> Check<Self> {
        if let Precision::InternalUnit(unit) = &precision {
            check(unit.is_positive(), "invalid accounting precision")?;
            let represented = |value: &Amount| (value / unit).is_integer();
            check(
                state.cash.values().all(represented)
                    && represented(&state.vault)
                    && represented(&state.surplus)
                    && state.markets.values().all(|m| {
                        represented(&m.available)
                            && m.legs.values().all(|l| {
                                represented(&l.realized)
                                    && represented(&l.open)
                                    && represented(&l.funding)
                            })
                    }),
                "source below accounting precision",
            )?;
        }
        let market = state.markets.get(&target).ok_or("unknown cutoff market")?;
        check(
            !market.verified_debtors.is_empty(),
            "verified default required",
        )?;
        for name in &market.verified_debtors {
            let leg = market.legs.get(name).ok_or("missing debtor")?;
            let cash = state.cash.get(name).ok_or("missing debtor cash")?;
            check(
                leg.isolated && cash + leg.signed() < Amount::zero(),
                "unverified isolated deficit",
            )?;
        }
        let book = Self {
            state,
            target,
            precision,
            market_dust: Amount::zero(),
            principal: Owners::new(),
            postings: Vec::new(),
            seal: None,
        };
        book.audit()?;
        Ok(book)
    }

    fn market(&self) -> &Market {
        &self.state.markets[&self.target]
    }
    fn market_mut(&mut self) -> &mut Market {
        self.state.markets.get_mut(&self.target).unwrap()
    }
    pub fn terms(&self) -> Option<&Seal> {
        self.seal.as_ref()
    }
    pub fn cash(&self, owner: &str) -> Option<&Amount> {
        self.state.cash.get(owner)
    }

    pub fn market_dust(&self) -> &Amount {
        &self.market_dust
    }

    fn historical(&self, owner: &str) -> Amount {
        self.seal
            .as_ref()
            .and_then(|seal| {
                seal.rights.get(owner).map(|r| {
                    self.precision.credit(r.face() * &seal.ratio)
                        - self.precision.credit(&r.consumed_face * &seal.ratio)
                })
            })
            .unwrap_or_default()
    }

    pub fn health(&self, owner: &str) -> Check<Amount> {
        let mut surplus = self.cash(owner).ok_or("unknown account")?.clone()
            + self.historical(owner)
            + self.principal.get(owner).cloned().unwrap_or_default();
        for m in self.state.markets.values() {
            if let Some(leg) = m.legs.get(owner) {
                let magnitude = Amount::from_integer(leg.lots.unsigned_abs().into());
                surplus += leg.signed()
                    - magnitude * &m.mark * whole(m.maintenance_bps.into()) / whole(10000);
            }
        }
        Ok(surplus)
    }

    pub fn apply(&mut self, step: Step<'_>) -> Check {
        let mut next = self.clone();
        next.step(step)?;
        next.audit()?;
        *self = next;
        Ok(())
    }

    fn collect(&mut self, owner: &str) -> Check {
        let leg = self.market().legs.get(owner).ok_or("unknown position")?;
        // The v0.3 fixture can pre-settle realized categories. Opposite-signed
        // realized categories need their own explicit netting boundary here.
        check(
            !(&leg.realized * &leg.funding).is_negative(),
            "mixed realized categories require settlement",
        )?;
        let cash = self.state.cash.get_mut(owner).ok_or("missing cash")?;
        let market = self.state.markets.get_mut(&self.target).unwrap();
        let leg = market.legs.get_mut(owner).unwrap();
        for obligation in [&mut leg.funding, &mut leg.realized] {
            if obligation.is_negative() && cash.is_positive() {
                check(
                    leg.isolated,
                    "shared cash requires complete cross collection",
                )?;
                let debit = cash.clone().min(-obligation.clone());
                *cash -= &debit;
                *obligation += &debit;
                market.available += debit;
            }
        }
        Ok(())
    }

    fn step(&mut self, step: Step<'_>) -> Check {
        use Step::*;
        match step {
            Collect(owner) => {
                check(self.seal.is_none(), "snapshot sealed")?;
                self.collect(owner)
            }
            ConvertFlatReceipt(owner) => {
                check(
                    self.seal.is_none() && !self.principal.contains_key(owner),
                    "existing receipt or seal",
                )?;
                let leg = self.market().legs.get(owner).ok_or("missing position")?;
                check(leg.isolated && leg.lots == 0, "flat isolated receipt only")?;
                self.collect(owner)?;
                let cash = std::mem::take(self.state.cash.get_mut(owner).unwrap());
                self.principal.insert(owner.to_owned(), cash);
                Ok(())
            }
            WriteOff(owner) => {
                check(
                    self.seal.is_none() && self.market().verified_debtors.contains(owner),
                    "verified unresolved case required",
                )?;
                check(
                    self.cash(owner).is_some_and(Amount::is_zero),
                    "collect cash before write-off",
                )?;
                check(
                    self.market()
                        .legs
                        .values()
                        .any(|leg| leg.signed().is_positive()),
                    "no profit cohort; retain unresolved debt",
                )?;
                let leg = self.market_mut().legs.get_mut(owner).unwrap();
                check(
                    leg.lots == 0
                        && leg.isolated
                        && !leg.realized.is_positive()
                        && !leg.funding.is_positive(),
                    "exhausted flat isolated debtor required",
                )?;
                let debt = -leg.signed();
                check(debt.is_positive(), "no debt to cancel")?;
                leg.realized = Amount::zero();
                leg.funding = Amount::zero();
                self.postings
                    .push(Posting::WriteOff(owner.to_owned(), debt));
                Ok(())
            }
            Seal => self.seal_cutoff(),
            Redeem {
                owner,
                signer,
                face,
            } => {
                check(
                    owner == signer && face.is_positive(),
                    "claimant and positive request required",
                )?;
                for market in self.state.markets.values() {
                    if let Some(leg) = market.legs.get(owner) {
                        check(
                            &leg.realized + &leg.funding + leg.open.clone().min(Amount::zero())
                                >= Amount::zero(),
                            "settle due obligations before profit payment",
                        )?;
                    }
                }
                let seal = self.seal.as_mut().ok_or("unsealed")?;
                let r = seal.rights.get_mut(owner).ok_or("no right")?;
                check(
                    &r.consumed_face + &face <= r.unlocked_face(),
                    "locked or consumed face",
                )?;
                if let Precision::InternalUnit(unit) = &self.precision {
                    check((&face / unit).is_integer(), "unrepresentable face request")?;
                }
                let prior = self.precision.credit(&r.consumed_face * &seal.ratio);
                r.consumed_face += face;
                let amount = self.precision.credit(&r.consumed_face * &seal.ratio) - prior;
                seal.remaining -= &amount;
                *self.state.cash.get_mut(owner).unwrap() += amount;
                Ok(())
            }
            FundPrincipal { owner, signer } => {
                check(owner == signer, "receipt owner required")?;
                let amount = self.principal.get_mut(owner).ok_or("unknown receipt")?;
                check(amount.is_positive(), "principal exhausted")?;
                *self.state.cash.get_mut(owner).unwrap() += std::mem::take(amount);
                Ok(())
            }
            CloseAtCutoff { long, short, lots } => {
                check(
                    self.seal.is_some() && long != short && lots > 0,
                    "sealed opposing positions required",
                )?;
                let qty = i64::try_from(lots).map_err(|_| "lot bound")?;
                for (owner, signed) in [(long, qty), (short, -qty)] {
                    let leg = self
                        .market_mut()
                        .legs
                        .get_mut(owner)
                        .ok_or("missing close side")?;
                    check(
                        leg.lots.signum() == signed.signum() && leg.lots.unsigned_abs() >= lots,
                        "both sides must reduce actual exposure",
                    )?;
                    check(leg.open.is_zero(), "changed mark")?;
                    leg.lots -= signed;
                    if let Some(r) = self.seal.as_mut().unwrap().rights.get_mut(owner) {
                        r.closed_lots += lots;
                    }
                }
                Ok(())
            }
        }
    }

    fn seal_cutoff(&mut self) -> Check {
        check(self.seal.is_none(), "already sealed")?;
        // Walk the complete frozen reference book. The caller supplies no
        // denominator, membership list, available insurance or reserve amount.
        let mut rights = Owners::new();
        for (owner, leg) in &self.market().legs {
            if self.market().verified_debtors.contains(owner) {
                check(
                    leg.lots == 0 && leg.signed().is_zero(),
                    "unresolved default or exposure",
                )?;
            }
            check(
                !leg.realized.is_negative() && !leg.open.is_negative(),
                "resolve trading losses before seal",
            )?;
            let mut open_face = leg.open.clone();
            let mut funding_face = leg.funding.clone();
            if funding_face.is_negative() {
                check(
                    self.state.cash[owner].is_zero(),
                    "collect due funding first",
                )?;
                // Offset within this owner's market. No pool movement, and the
                // surviving open face keeps its original closed-quantity lock.
                check(
                    leg.realized.is_zero(),
                    "settle mixed realized categories first",
                )?;
                open_face += &funding_face;
                check(
                    !open_face.is_negative(),
                    "outstanding debt exceeds historical gain",
                )?;
                funding_face = Amount::zero();
            }
            if leg.signed().is_positive() {
                rights.insert(
                    owner.clone(),
                    Right {
                        flat_face: &leg.realized + funding_face,
                        open_face,
                        source_lots: leg.lots.unsigned_abs(),
                        closed_lots: 0,
                        consumed_face: Amount::zero(),
                    },
                );
            }
        }
        let gross: Amount = rights.values().map(Right::face).sum();
        let reserved = gross.clone().min(self.market().available.clone());
        let ratio = if gross.is_zero() {
            Amount::one()
        } else {
            &reserved / &gross
        };
        let mut rounding = Amount::zero();
        for (owner, right) in &rights {
            let exact = right.face() * &ratio;
            rounding += &exact - self.precision.credit(exact.clone());
            let loss = right.face() * (Amount::one() - &ratio);
            if loss.is_positive() {
                self.postings.push(Posting::Impair(owner.clone(), loss));
            }
        }
        for leg in self.market_mut().legs.values_mut() {
            leg.realized = Amount::zero();
            leg.funding = Amount::zero();
            leg.open = Amount::zero();
        }
        // The complete pass above covers each owner, including open and flat
        // categories. Only now is its aggregate residue a funded market allocation.
        if rounding.is_positive() {
            self.postings.push(Posting::ToMarketDust(rounding.clone()));
            self.market_dust += &rounding;
        }
        self.market_mut().available -= &reserved;
        self.seal = Some(Seal {
            gross,
            initial_reserve: reserved.clone(),
            remaining: reserved - rounding,
            rights,
            ratio,
        });
        Ok(())
    }

    pub fn audit(&self) -> Check {
        let principal: Amount = self.principal.values().sum();
        let cash: Amount = self.state.cash.values().sum();
        check(
            self.state
                .cash
                .values()
                .chain(self.principal.values())
                .all(|a| !a.is_negative())
                && !self.state.surplus.is_negative(),
            "negative funded allocation",
        )?;
        let posted_dust: Amount = self
            .postings
            .iter()
            .filter_map(|p| match p {
                Posting::ToMarketDust(amount) => Some(amount),
                _ => None,
            })
            .sum();
        check(
            posted_dust == self.market_dust && !posted_dust.is_negative(),
            "dust provenance",
        )?;
        let mut allocated = cash + &self.state.surplus + &self.market_dust;
        for (mid, m) in &self.state.markets {
            check(
                m.mark.is_positive() && m.maintenance_bps <= 10000 && !m.available.is_negative(),
                "invalid market",
            )?;
            let exposure: num_bigint::BigInt = m
                .legs
                .values()
                .map(|l| num_bigint::BigInt::from(l.lots))
                .sum();
            check(exposure.is_zero(), "signed exposure")?;
            check(
                m.legs.iter().all(|(owner, leg)| {
                    self.state.cash.contains_key(owner) && (leg.lots != 0 || leg.open.is_zero())
                }),
                "unowned or invalid flat obligation",
            )?;
            let mut claims: Amount = m.legs.values().map(Leg::signed).sum();
            let mut settlement = m.available.clone();
            let mut journal: Amount = m.prior_adjustments.iter().sum();
            if *mid == self.target {
                settlement += &principal;
                claims += &principal;
                journal += self.postings.iter().map(Posting::signed).sum::<Amount>();
                if let Some(s) = &self.seal {
                    check(
                        !s.remaining.is_negative() && s.remaining <= s.initial_reserve,
                        "reserve bounds",
                    )?;
                    let owner_budgets: Amount = s
                        .rights
                        .values()
                        .map(|r| self.precision.credit(r.face() * &s.ratio))
                        .sum();
                    check(
                        owner_budgets + &self.market_dust == s.initial_reserve,
                        "owner budgets and dust",
                    )?;
                    let mut remaining = Amount::zero();
                    for (owner, r) in &s.rights {
                        check(
                            r.closed_lots <= r.source_lots && r.consumed_face <= r.unlocked_face(),
                            "claim limit",
                        )?;
                        remaining += self.historical(owner);
                    }
                    check(remaining == s.remaining, "exclusive creditor reserve")?;
                    claims += remaining;
                    settlement += &s.remaining;
                }
            }
            check(
                claims - &settlement + journal == Amount::zero(),
                "signed claims",
            )?;
            allocated += settlement;
        }
        check(allocated == self.state.vault, "funded custody")
    }
}

#[cfg(test)]
mod tests;
