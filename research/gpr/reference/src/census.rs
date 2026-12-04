//! In-process reference for the frozen membership contract. The registry owns
//! the source rows. Submission supplies identities and sequences, never balances.
//! The eventual clearing adapter must enforce registration at obligation creation.
use super::{check, whole, Amount, Check, Owners};
use num_traits::{Signed, Zero};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Origin {
    Isolated([u8; 32]),
    CrossSlot([u8; 32]),
    CollectiveReceipt([u8; 32]),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Scope {
    pub market: u32,
    pub generation: u64,
    pub registry_revision: u64,
    pub mark: i128,
    pub funding_index: i128,
    pub funding_epoch: u64,
    pub policy_revision: u64,
}

/// One financial account or committed lane. A shared authority can own several.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum CapitalScope {
    Trader([u8; 32]),
    CommittedLane([u8; 32]),
}

/// A prepared source obligation, after collection and category reconciliation.
/// Principal is accounted separately even when it shares a receipt with profit.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Row {
    pub id: Origin,
    pub sequence: u64,
    pub owner: String,
    pub capital: CapitalScope,
    pub face: Amount,
    pub principal: Amount,
}

/// Source identity and wallet binding from the reference fixture's canonical registry.
/// Liability stays keyed by the source. The owner's wallet enters the rounding pass.
#[derive(Clone)]
pub struct IsolatedBinding<'a> {
    pub source: &'a str,
    pub position: [u8; 32],
    pub owner: &'a str,
    pub capital: CapitalScope,
    pub sequence: u64,
}

#[derive(Default)]
pub struct Registry {
    slots: Vec<Option<Row>>,
    enrolled: BTreeSet<Origin>,
    revision: u64,
    market: u32,
}

impl Registry {
    pub fn new(market: u32) -> Self {
        Self {
            market,
            ..Self::default()
        }
    }
    /// Import surviving flat faces after collection and verified debt resolution.
    /// Inputs are the canonical source bindings, never submitted recovery amounts.
    pub fn from_prepared_isolated(
        book: &super::Book,
        bindings: &[IsolatedBinding<'_>],
    ) -> Check<Self> {
        book.audit()?;
        let market = book.market();
        check(
            book.seal.is_none() && book.principal.is_empty() && bindings.len() == market.legs.len(),
            "incomplete isolated book",
        )?;
        let mut registry = Self::new(u32::from(book.target));
        let mut seen = BTreeSet::new();
        for binding in bindings {
            let leg = market
                .legs
                .get(binding.source)
                .ok_or("unknown isolated source")?;
            check(
                seen.insert(binding.source)
                    && leg.isolated
                    && leg.lots == 0
                    && leg.open.is_zero()
                    && !leg.funding.is_negative()
                    && !leg.realized.is_negative()
                    && (!market.verified_debtors.contains(binding.source)
                        || leg.signed().is_zero()),
                "unprepared isolated liability",
            )?;
            registry.enroll(Row {
                id: Origin::Isolated(binding.position),
                sequence: binding.sequence,
                owner: binding.owner.to_owned(),
                capital: binding.capital.clone(),
                face: leg.signed(),
                principal: Amount::zero(),
            })?;
        }
        Ok(registry)
    }
    pub fn revision(&self) -> u64 {
        self.revision
    }

    pub fn enroll(&mut self, row: Row) -> Check<usize> {
        check(
            !row.face.is_negative() && !row.principal.is_negative() && !row.owner.is_empty(),
            "invalid prepared obligation",
        )?;
        let next = self
            .revision
            .checked_add(1)
            .ok_or("registry revision exhausted")?;
        check(
            self.enrolled.insert(row.id.clone()),
            "duplicate obligation identity",
        )?;
        self.revision = next;
        self.slots.push(Some(row));
        Ok(self.slots.len() - 1)
    }

    /// Model the clearing adapter's verified retirement of an empty obligation.
    /// Its immutable ordinal remains addressable for a later census.
    pub fn retire(&mut self, ordinal: usize, id: &Origin) -> Check {
        let row = self
            .slots
            .get(ordinal)
            .and_then(Option::as_ref)
            .ok_or("missing obligation")?;
        check(
            &row.id == id && row.face.is_zero() && row.principal.is_zero(),
            "outstanding or wrong obligation",
        )?;
        self.revision = self
            .revision
            .checked_add(1)
            .ok_or("registry revision exhausted")?;
        self.slots[ordinal] = None;
        Ok(())
    }

    pub fn freeze(&self, scope: Scope) -> Check<Cursor<'_>> {
        check(
            scope.market == self.market
                && scope.registry_revision == self.revision
                && scope.mark > 0
                && scope.generation > 0
                && scope.policy_revision > 0,
            "stale cutoff",
        )?;
        Ok(Cursor {
            source: self,
            scope,
            next: 0,
            totals: BTreeMap::new(),
            by_capital: BTreeMap::new(),
            protected: Amount::zero(),
        })
    }
}

pub type Witness = Option<(Origin, u64)>;

pub struct Cursor<'a> {
    source: &'a Registry,
    scope: Scope,
    next: usize,
    totals: Owners<Amount>,
    by_capital: Owners<BTreeMap<CapitalScope, Amount>>,
    protected: Amount,
}

impl Cursor<'_> {
    /// A borrowed immutable source models the freeze. On chain this requires
    /// enforceable mutation guards or versioned snapshots on every writer.
    pub fn visit(&mut self, scope: &Scope, first: usize, entries: &[Witness]) -> Check {
        check(
            scope == &self.scope && self.next == first,
            "wrong snapshot or cursor",
        )?;
        check(
            !entries.is_empty() && entries.len() <= 16,
            "invalid batch length",
        )?;
        let end = first.checked_add(entries.len()).ok_or("cursor overflow")?;
        let page = self
            .source
            .slots
            .get(first..end)
            .ok_or("past frozen extent")?;
        for (canonical, witness) in page.iter().zip(entries) {
            check(
                canonical.as_ref().map(|r| (&r.id, r.sequence))
                    == witness.as_ref().map(|(id, sequence)| (id, *sequence)),
                "wrong source row or sequence",
            )?;
        }
        // All fallible witness checks precede publication of any page totals.
        for row in page.iter().flatten() {
            *self.totals.entry(row.owner.clone()).or_default() += &row.face;
            *self
                .by_capital
                .entry(row.owner.clone())
                .or_default()
                .entry(row.capital.clone())
                .or_default() += &row.face;
            self.protected += &row.principal;
        }
        self.next = end;
        Ok(())
    }

    pub fn completed(&self) -> Check<(&Owners<Amount>, &Amount)> {
        check(self.next == self.source.slots.len(), "incomplete cutoff")?;
        Ok((&self.totals, &self.protected))
    }
}

#[derive(Debug, PartialEq, Eq)]
pub struct OwnerAllocation {
    /// Whole internal units independently attributable to each source scope.
    pub local: BTreeMap<CapitalScope, Amount>,
    joint: Amount,
    // Exact unconsumed fractions within this generation, excluded from scope margin.
    contributors: BTreeMap<CapitalScope, Amount>,
    pub credited_to_owner: Amount,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Distribution {
    owners: Owners<OwnerAllocation>,
    pub dust: Amount,
    reserved_at_seal: Amount,
    reserve_remaining: Amount,
    scope: Scope,
}

/// Evidence supplied by the reference adapter for the original capital scope.
/// A notice or expired timer alone cannot establish verified retirement.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum CapitalStatus {
    FreeOfObligations,
    Active,
    Notice,
    RetiredAndSettled,
}

pub struct CapitalEvidence {
    pub owner: String,
    pub status: CapitalStatus,
}

impl Cursor<'_> {
    /// Inputs are integer internal accounting units. Available here is the
    /// exclusively assigned profit funding after the protected principal carveout.
    pub fn distribute(&self, available: Amount) -> Check<Distribution> {
        let (faces, _) = self.completed()?;
        check(
            !available.is_negative()
                && available.is_integer()
                && self
                    .by_capital
                    .values()
                    .flat_map(|scopes| scopes.values())
                    .all(Amount::is_integer),
            "expected internal units",
        )?;
        let gross: Amount = faces.values().sum();
        let funded = available.min(gross.clone());
        let ratio = if gross.is_zero() {
            Amount::from_integer(1.into())
        } else {
            &funded / gross
        };
        let mut owners = Owners::new();
        let mut dust = Amount::zero();
        for (owner, scopes) in &self.by_capital {
            let entitlement = &faces[owner] * &ratio;
            let rounded = entitlement.floor();
            dust += entitlement - &rounded;
            let mut local = BTreeMap::new();
            let mut contributors = BTreeMap::new();
            for (scope, face) in scopes {
                let exact = face * &ratio;
                if !exact.is_integer() {
                    contributors.insert(scope.clone(), &exact - exact.floor());
                }
                local.insert(scope.clone(), exact.floor());
            }
            let joint = rounded - local.values().sum::<Amount>();
            owners.insert(
                owner.clone(),
                OwnerAllocation {
                    local,
                    joint,
                    contributors,
                    credited_to_owner: Amount::zero(),
                },
            );
        }
        let allocation = Distribution {
            owners,
            reserve_remaining: &funded - &dust,
            dust,
            reserved_at_seal: funded,
            scope: self.scope.clone(),
        };
        allocation.audit()?;
        Ok(allocation)
    }
}

impl Distribution {
    pub fn audit(&self) -> Check {
        let mut owed = Amount::zero();
        let mut credited = Amount::zero();
        for account in self.owners.values() {
            let fractions: Amount = account.contributors.values().sum();
            check(
                account.joint == fractions.floor()
                    && account
                        .contributors
                        .values()
                        .all(|v| !v.is_negative() && v < &whole(1)),
                "invalid joint remainder",
            )?;
            owed += account.local.values().sum::<Amount>() + &account.joint;
            credited += &account.credited_to_owner;
        }
        check(
            self.dust.is_integer()
                && !self.dust.is_negative()
                && owed == self.reserve_remaining
                && owed + credited + &self.dust == self.reserved_at_seal,
            "owner allocations and dust exceed backing",
        )
    }

    /// Redeem the whole units available from the evidenced cleared scopes. The owner
    /// can specify their preferred source order with fund_joint_in_order.
    pub fn fund_joint(
        &mut self,
        scope: &Scope,
        owner: &str,
        signer: &str,
        state: &BTreeMap<CapitalScope, CapitalEvidence>,
    ) -> Check {
        let sources: Vec<_> = state.keys().cloned().collect();
        self.fund_joint_in_order(scope, owner, signer, state, &sources)
    }

    pub fn fund_joint_in_order(
        &mut self,
        scope: &Scope,
        owner: &str,
        signer: &str,
        state: &BTreeMap<CapitalScope, CapitalEvidence>,
        requested: &[CapitalScope],
    ) -> Check {
        check(
            scope == &self.scope && owner == signer,
            "wrong generation or signer",
        )?;
        self.audit()?;
        let allocation = self.owners.get_mut(owner).ok_or("unknown owner")?;
        check(allocation.joint.is_positive(), "no joint reserve")?;
        let mut eligible = Vec::new();
        let mut seen = BTreeSet::new();
        let mut available = Amount::zero();
        for source in requested {
            check(seen.insert(source), "duplicate scope")?;
            let Some(fraction) = allocation.contributors.get(source) else {
                continue;
            };
            let evidence = state.get(source).ok_or("missing scope evidence")?;
            check(evidence.owner == owner, "wrong scope owner")?;
            let cleared = match source {
                CapitalScope::Trader(_) => evidence.status == CapitalStatus::FreeOfObligations,
                CapitalScope::CommittedLane(_) => {
                    evidence.status == CapitalStatus::RetiredAndSettled
                }
            };
            if cleared && fraction.is_positive() {
                eligible.push(source);
                available += fraction;
            }
        }
        let paid = available.floor();
        check(
            paid.is_positive() && paid <= allocation.joint,
            "no whole unit available",
        )?;
        // Consume precisely what funded this transfer. Never remember a transient
        // permission as permanently cleared, or reuse a fraction on a later request.
        let mut needed = paid.clone();
        for source in eligible {
            let remaining = allocation.contributors.get_mut(source).unwrap();
            let debit = needed.clone().min(remaining.clone());
            *remaining -= &debit;
            needed -= debit;
        }
        allocation.joint -= &paid;
        allocation.credited_to_owner += &paid;
        self.reserve_remaining -= paid;
        self.audit()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::whole;
    fn row(id: Origin, owner: &str, face: i64, principal: i64) -> Row {
        Row {
            id,
            owner: owner.into(),
            capital: CapitalScope::Trader([9; 32]),
            sequence: 7,
            face: whole(face),
            principal: whole(principal),
        }
    }

    #[test]
    fn frozen_pages_bind_each_obligation_and_group_owners_across_origins() {
        let a = Origin::Isolated([1; 32]);
        let b = Origin::CrossSlot([2; 32]);
        let r = Origin::CollectiveReceipt([3; 32]);
        let t = Origin::Isolated([4; 32]);
        let mut registry = Registry::new(8);
        for item in [
            row(a.clone(), "alice", 1, 0),
            row(b.clone(), "bob", 1, 0),
            row(r.clone(), "alice", 1, 100),
            row(t.clone(), "retired", 0, 0),
        ] {
            registry.enroll(item).unwrap();
        }
        assert!(registry.enroll(row(a.clone(), "mallory", 0, 0)).is_err());
        assert!(registry.retire(2, &r).is_err());
        registry.retire(3, &t).unwrap();
        let scope = Scope {
            market: 8,
            generation: 1,
            registry_revision: registry.revision(),
            mark: 150,
            funding_index: -1,
            funding_epoch: 7,
            policy_revision: 2,
        };
        let mut cursor = registry.freeze(scope.clone()).unwrap();
        let witness = |id: &Origin| Some((id.clone(), 7));
        assert!(cursor.completed().is_err());
        assert!(cursor
            .visit(&scope, 0, &[witness(&a), witness(&a)])
            .is_err());
        assert!(cursor
            .visit(&scope, 0, &[witness(&a), Some((b.clone(), 8))])
            .is_err());
        assert!(cursor.visit(&scope, 1, &[witness(&b)]).is_err());
        for stale in [
            Scope {
                generation: 2,
                ..scope.clone()
            },
            Scope {
                market: 9,
                ..scope.clone()
            },
            Scope {
                funding_epoch: 8,
                ..scope.clone()
            },
            Scope {
                mark: 151,
                ..scope.clone()
            },
            Scope {
                registry_revision: 0,
                ..scope.clone()
            },
            Scope {
                policy_revision: 3,
                ..scope.clone()
            },
        ] {
            assert!(cursor.visit(&stale, 0, &[witness(&a)]).is_err());
        }
        cursor
            .visit(&scope, 0, &[witness(&a), witness(&b)])
            .unwrap();
        assert!(cursor.visit(&scope, 0, &[witness(&a)]).is_err());
        assert!(cursor.visit(&scope, 2, &[None, None]).is_err());
        cursor.visit(&scope, 2, &[witness(&r)]).unwrap();
        assert!(cursor.completed().is_err());
        cursor.visit(&scope, 3, &[None]).unwrap();
        let (owners, principal) = cursor.completed().unwrap();
        assert_eq!(owners["alice"], whole(2));
        assert_eq!(owners["bob"], whole(1));
        assert_eq!(principal, &whole(100));
        assert!(cursor.visit(&scope, 4, &[None]).is_err());
    }
}

#[cfg(test)]
mod joint_tests {
    use super::*;
    use crate::whole;
    #[test]
    fn jointly_earned_unit_protects_both_capital_scopes_until_release() {
        let free = CapitalScope::Trader([1; 32]);
        let lane = CapitalScope::CommittedLane([2; 32]);
        let bob = CapitalScope::Trader([3; 32]);
        let mut reg = Registry::new(7);
        let mut witnesses = Vec::new();
        for (i, (owner, capital, face)) in [
            ("alice", free.clone(), 1),
            ("alice", lane.clone(), 1),
            ("bob", bob, 3),
        ]
        .into_iter()
        .enumerate()
        {
            let id = Origin::Isolated([i as u8; 32]);
            reg.enroll(Row {
                id: id.clone(),
                sequence: 1,
                owner: owner.into(),
                capital,
                face: whole(face),
                principal: whole(0),
            })
            .unwrap();
            witnesses.push(Some((id, 1)));
        }
        let scope = Scope {
            market: 7,
            generation: 2,
            registry_revision: reg.revision(),
            mark: 100,
            funding_epoch: 1,
            funding_index: 0,
            policy_revision: 3,
        };
        let mut cursor = reg.freeze(scope.clone()).unwrap();
        cursor.visit(&scope, 0, &witnesses[..2]).unwrap();
        assert!(cursor.distribute(whole(3)).is_err());
        cursor.visit(&scope, 2, &witnesses[2..]).unwrap();
        let mut dist = cursor.distribute(whole(3)).unwrap();
        // Alice contributes 0.2 unit to dust and Bob contributes 0.8.
        assert_eq!(dist.dust, whole(1));
        assert_eq!(dist.owners["alice"].joint, whole(1));
        assert!(dist.owners["alice"].local.values().all(Amount::is_zero));
        assert!(dist.owners["alice"].credited_to_owner.is_zero());
        let mut state = BTreeMap::from([(
            free.clone(),
            CapitalEvidence {
                owner: "alice".into(),
                status: CapitalStatus::FreeOfObligations,
            },
        )]);
        for status in [
            CapitalStatus::Active,
            CapitalStatus::Notice,
            CapitalStatus::FreeOfObligations,
        ] {
            state.insert(
                lane.clone(),
                CapitalEvidence {
                    owner: "alice".into(),
                    status,
                },
            );
            assert!(dist.fund_joint(&scope, "alice", "alice", &state).is_err());
            assert_eq!(dist.owners["alice"].joint, whole(1));
            dist.audit().unwrap();
        }
        state.insert(
            lane,
            CapitalEvidence {
                owner: "alice".into(),
                status: CapitalStatus::RetiredAndSettled,
            },
        );
        assert!(dist.fund_joint(&scope, "alice", "bob", &state).is_err());
        assert!(dist
            .fund_joint(
                &Scope {
                    generation: 3,
                    ..scope.clone()
                },
                "alice",
                "alice",
                &state
            )
            .is_err());
        state.get_mut(&free).unwrap().status = CapitalStatus::Active;
        assert!(dist.fund_joint(&scope, "alice", "alice", &state).is_err());
        state.get_mut(&free).unwrap().status = CapitalStatus::FreeOfObligations;
        dist.fund_joint(&scope, "alice", "alice", &state).unwrap();
        dist.audit().unwrap();
        assert_eq!(dist.owners["alice"].credited_to_owner, whole(1));
        assert!(dist.owners["alice"].joint.is_zero());
        assert!(dist.fund_joint(&scope, "alice", "alice", &state).is_err());
    }
}

#[cfg(test)]
mod multiscope {
    use super::*;
    use crate::whole;

    #[test]
    fn already_released_scopes_do_not_prevent_payment_for_a_three_scope_owner() {
        let mut reg = Registry::new(1);
        let mut witnesses = Vec::new();
        let mut evidence = BTreeMap::new();
        for i in 0..4 {
            let owner = if i == 3 { "bob" } else { "alice" };
            let id = Origin::Isolated([i; 32]);
            let capital = CapitalScope::Trader([i; 32]);
            reg.enroll(Row {
                id: id.clone(),
                sequence: 1,
                owner: owner.into(),
                capital: capital.clone(),
                face: whole(if i == 3 { 2 } else { 1 }),
                principal: Amount::zero(),
            })
            .unwrap();
            witnesses.push(Some((id, 1)));
            evidence.insert(
                capital,
                CapitalEvidence {
                    owner: owner.into(),
                    status: CapitalStatus::FreeOfObligations,
                },
            );
        }
        let scope = Scope {
            market: 1,
            generation: 1,
            registry_revision: reg.revision(),
            mark: 100,
            funding_index: 0,
            funding_epoch: 1,
            policy_revision: 1,
        };
        let mut cursor = reg.freeze(scope.clone()).unwrap();
        cursor.visit(&scope, 0, &witnesses).unwrap();
        // Three 0.4 rights fund exactly one jointly held internal unit.
        let mut budget = cursor.distribute(whole(2)).unwrap();
        assert_eq!(budget.owners["alice"].joint, whole(1));
        let third = CapitalScope::Trader([2; 32]);
        evidence.get_mut(&third).unwrap().status = CapitalStatus::Active;
        assert!(budget
            .fund_joint(&scope, "alice", "alice", &evidence)
            .is_err());
        evidence.get_mut(&third).unwrap().status = CapitalStatus::FreeOfObligations;
        budget
            .fund_joint(&scope, "alice", "alice", &evidence)
            .unwrap();
        budget.audit().unwrap();
        assert_eq!(budget.owners["alice"].credited_to_owner, whole(1));
    }
}

#[cfg(test)]
mod partial_joint_release {
    use super::*;

    #[test]
    fn two_retired_lanes_unlock_one_unit_and_the_last_unlocks_one_more() {
        let mut registry = Registry::new(4);
        let mut witnesses = Vec::new();
        let mut state = BTreeMap::new();
        let lanes = (0..3)
            .map(|i| CapitalScope::CommittedLane([i; 32]))
            .collect::<Vec<_>>();
        // 7 funded units against 10 face. Three lanes belong to Alice and earn 0.7 each.
        for (i, capital) in lanes
            .iter()
            .cloned()
            .chain([CapitalScope::Trader([3; 32])])
            .enumerate()
        {
            let alice = matches!(capital, CapitalScope::CommittedLane(_));
            let owner = if alice { "alice" } else { "bob" };
            let id = Origin::Isolated([i as u8; 32]);
            registry
                .enroll(Row {
                    id: id.clone(),
                    sequence: 1,
                    owner: owner.into(),
                    capital: capital.clone(),
                    face: whole(if alice { 1 } else { 7 }),
                    principal: whole(0),
                })
                .unwrap();
            witnesses.push(Some((id, 1)));
            if alice {
                state.insert(
                    capital,
                    CapitalEvidence {
                        owner: owner.into(),
                        status: CapitalStatus::Active,
                    },
                );
            }
        }
        let scope = Scope {
            market: 4,
            generation: 1,
            registry_revision: registry.revision(),
            mark: 100,
            funding_epoch: 0,
            funding_index: 0,
            policy_revision: 1,
        };
        let mut cursor = registry.freeze(scope.clone()).unwrap();
        cursor.visit(&scope, 0, &witnesses).unwrap();
        let mut budget = cursor.distribute(whole(7)).unwrap();
        assert_eq!(budget.owners["alice"].joint, whole(2));
        assert_eq!(budget.dust, whole(1));
        for index in [0, 1] {
            state.get_mut(&lanes[index]).unwrap().status = CapitalStatus::RetiredAndSettled;
        }
        assert!(budget
            .fund_joint_in_order(
                &scope,
                "alice",
                "alice",
                &state,
                &[lanes[0].clone(), lanes[0].clone()]
            )
            .is_err());
        budget.fund_joint(&scope, "alice", "alice", &state).unwrap();
        assert_eq!(
            (
                budget.owners["alice"].joint.clone(),
                budget.owners["alice"].credited_to_owner.clone()
            ),
            (whole(1), whole(1))
        );
        assert!(budget.fund_joint(&scope, "alice", "alice", &state).is_err());
        assert_eq!(
            budget.owners["alice"].contributors[&lanes[2]],
            whole(7) / whole(10)
        );
        state.get_mut(&lanes[2]).unwrap().status = CapitalStatus::RetiredAndSettled;
        budget.fund_joint(&scope, "alice", "alice", &state).unwrap();
        assert_eq!(
            (
                budget.owners["alice"].joint.clone(),
                budget.owners["alice"].credited_to_owner.clone()
            ),
            (whole(0), whole(2))
        );
        assert!(budget.fund_joint(&scope, "alice", "alice", &state).is_err());
        assert_eq!(
            budget.owners["bob"].local.values().sum::<Amount>(),
            whole(4)
        );
        budget.audit().unwrap();
    }
}

#[cfg(test)]
mod scale;
