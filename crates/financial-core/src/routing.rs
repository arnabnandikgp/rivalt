//! Pure candidate and page checks. Clearing authenticates each supplied account
//! and materializes every occupied financial dependency before calling these plans.
use crate::{risk::Contribution, Error, Position, Result};

#[derive(Debug, PartialEq, Eq, Copy, Clone)]
pub struct PageId {
    pub market: u32,
    pub shard: u16,
    pub short: bool,
    pub page: i64,
}

pub fn destination(
    market: u32,
    shard: u16,
    width: i128,
    after: Position,
    cash: i128,
) -> Result<Option<PageId>> {
    let contribution = Contribution::isolated(after, cash)?;
    if contribution.q == 0 {
        return Ok(None);
    }
    let (_, page, _) = contribution.tick(width)?;
    Ok(Some(PageId {
        market,
        shard,
        short: contribution.q < 0,
        page: i64::try_from(page).map_err(|_| Error::Bounds)?,
    }))
}

#[derive(Debug, PartialEq, Eq)]
pub struct MissingPreparedPage(pub PageId);

/// Run after economic selection. A caller must propagate this error; giving a different
/// economically admissible allocation a second chance changes the order contract.
pub fn check_winning_pages(
    required: &[Option<PageId>],
    provided: &[PageId],
) -> core::result::Result<(), MissingPreparedPage> {
    for &page in required.iter().flatten() {
        if !provided.contains(&page) {
            return Err(MissingPreparedPage(page));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn missing_best_page_refuses_and_shared_page_can_be_named_once() {
        let long = Position::default().fill(1, 1_000_000, 0).unwrap();
        let old = destination(7, 3, 10, long, 2).unwrap().unwrap();
        let reversed = long.fill(-2, 1_000_000, 0).unwrap();
        let new = destination(7, 3, 10, reversed, 2).unwrap().unwrap();
        assert!(old.page < 0 && !old.short && new.short);
        assert_eq!(
            check_winning_pages(&[Some(old), Some(new)], &[old]),
            Err(MissingPreparedPage(new))
        );
        assert!(check_winning_pages(&[Some(old), Some(old), Some(new), None], &[new, old]).is_ok());
        assert_eq!(
            destination(7, 3, 10, long.fill(-1, 1_000_000, 0).unwrap(), 2),
            Ok(None)
        );
    }
}

#[derive(Debug, PartialEq, Eq, Copy, Clone)]
pub struct Candidate {
    pub id: u32,
    pub authority_epoch: u64,
    pub control_epoch: u64,
    pub shape_epoch: u64,
    pub depth_epoch: u64,
}

#[derive(Debug, Copy, Clone)]
pub enum Execution<const N: usize = 3> {
    Best,
    Explicit([u64; N]),
}

#[derive(Debug, Copy, Clone)]
pub struct Limits<const N: usize = 3> {
    pub candidates: [Candidate; N],
    pub buy: bool,
    pub quantity: u64,
    /// Maximum cost on buy, minimum proceeds on sell, including fee. Whole quote atoms.
    pub all_in: u64,
    pub max_fee: u64,
    pub execution: Execution<N>,
}

/// At the program boundary the registration, producer, current epochs, quote and depth
/// must be authenticated. Price sequence does not belong to the signed structural epochs.
#[derive(Debug, Copy, Clone)]
pub struct Quote {
    pub candidate: Candidate,
    pub live: bool,
    pub lots: u64,
    pub gross_atoms: u64,
}

#[derive(Debug, PartialEq, Eq, Copy, Clone)]
pub struct RouteTotals {
    pub gross_atoms: u64,
    pub fee_atoms: u64,
    pub all_in_atoms: u64,
}

impl<const N: usize> Limits<N> {
    pub fn check(&self, quotes: [Quote; N]) -> Result<RouteTotals> {
        if N == 0 || N > 3 || self.quantity == 0 || i128::from(self.quantity) > 2 * crate::MAX_LOTS
        {
            return Err(Error::Bounds);
        }
        let mut quantity = 0u64;
        let mut gross = 0u64;
        let mut legs = 0;
        for (i, (signed, current)) in self.candidates.iter().zip(quotes).enumerate() {
            if i > 0 && self.candidates[i - 1].id >= signed.id
                || signed.id != current.candidate.id
                || [
                    signed.authority_epoch,
                    signed.control_epoch,
                    signed.shape_epoch,
                    signed.depth_epoch,
                ]
                .contains(&0)
            {
                return Err(Error::Restricted);
            }
            if let Execution::Explicit(exact) = self.execution {
                if current.lots != exact[i] {
                    return Err(Error::Restricted);
                }
            }
            if current.lots == 0 {
                if current.gross_atoms != 0 {
                    return Err(Error::Bounds);
                }
                continue;
            }
            if !current.live || *signed != current.candidate || current.gross_atoms == 0 {
                return Err(Error::Restricted);
            }
            legs += 1;
            quantity = quantity.checked_add(current.lots).ok_or(Error::Bounds)?;
            gross = gross
                .checked_add(current.gross_atoms)
                .ok_or(Error::Bounds)?;
        }
        if legs > 2 || quantity != self.quantity || i128::from(gross) > crate::MAX_CASH {
            return Err(Error::Bounds);
        }
        let fee = u64::try_from(crate::settlement::route_fee(
            i128::from(gross) * crate::SCALE,
        )?)
        .map_err(|_| Error::Bounds)?;
        let net = if self.buy {
            gross.checked_add(fee)
        } else {
            gross.checked_sub(fee)
        }
        .ok_or(Error::Bounds)?;
        if fee > self.max_fee || (self.buy && net > self.all_in) || (!self.buy && net < self.all_in)
        {
            return Err(Error::Minimum);
        }
        Ok(RouteTotals {
            gross_atoms: gross,
            fee_atoms: fee,
            all_in_atoms: net,
        })
    }
}

#[cfg(test)]
mod limits_tests {
    use super::*;
    fn fixture() -> (Limits, [Quote; 3]) {
        let candidates = [1, 2, 3].map(|id| Candidate {
            id,
            authority_epoch: 1,
            control_epoch: 3,
            shape_epoch: 2,
            depth_epoch: 1,
        });
        let mut quotes = candidates.map(|candidate| Quote {
            candidate,
            live: true,
            lots: 1,
            gross_atoms: 2500,
        });
        quotes[1].lots = 0;
        quotes[1].gross_atoms = 0;
        (
            Limits {
                candidates,
                buy: true,
                quantity: 2,
                all_in: 5001,
                max_fee: 1,
                execution: Execution::Best,
            },
            quotes,
        )
    }
    #[test]
    fn actual_allocation_is_bounded_by_signed_limits() {
        let (mut order, mut quotes) = fixture();
        assert_eq!(
            order.check(quotes).unwrap(),
            RouteTotals {
                gross_atoms: 5000,
                fee_atoms: 1,
                all_in_atoms: 5001
            }
        );
        quotes[1].candidate.control_epoch += 1;
        assert!(order.check(quotes).is_ok()); // Unused maker may have a new epoch.
        quotes[2].candidate.shape_epoch += 1;
        assert_eq!(order.check(quotes), Err(Error::Restricted));
        quotes[2].candidate = order.candidates[2];
        quotes[0].gross_atoms += 1;
        assert_eq!(order.check(quotes), Err(Error::Minimum));
        quotes[0].gross_atoms -= 1;
        order.execution = Execution::Explicit([1, 1, 0]);
        assert_eq!(order.check(quotes), Err(Error::Restricted));
        order.execution = Execution::Explicit([1, 0, 1]);
        assert!(order.check(quotes).is_ok());
        quotes[1].candidate.id = 9;
        assert_eq!(order.check(quotes), Err(Error::Restricted));
    }
}

#[derive(Clone, Copy)]
pub struct Participant<'a> {
    pub id: [u8; 32],
    pub cash: u64,
    /// Funded quote units owned by this committed lane. Ordinary trader entitlements stay separate.
    pub funded_fraction: u64,
    pub reserved: u64,
    pub extra_risk_reservation: u64,
    pub base_limit: u64,
    /// Market IDs with an authoritative Pending policy affecting this participant.
    pub restricted_markets: &'a [u32],
    /// Canonical complete occupied portfolio, including the target row and flat claims.
    pub legs: &'a [(u32, Position, crate::risk::Snapshot)],
}

#[derive(Debug, Copy, Clone, PartialEq, Eq)]
pub struct Fill {
    pub position: Position,
    pub cash: u64,
    pub before: crate::risk::Health,
    pub after: crate::risk::Health,
}

impl Participant<'_> {
    fn monitored_health(
        &self,
        rows: &[(u32, Position, crate::risk::Snapshot)],
        normal: crate::risk::Health,
    ) -> Result<crate::default::PolicyHealth> {
        let mut withheld = 0i128;
        let mut matched = 0;
        for &(market, position, snapshot) in rows {
            if self.restricted_markets.contains(&market) {
                withheld = withheld
                    .checked_add(crate::risk::net_claim(position, snapshot)?.max(0))
                    .ok_or(Error::Arithmetic)?;
                matched += 1;
            }
        }
        if matched != self.restricted_markets.len() {
            return Err(Error::IncompletePortfolio);
        }
        crate::default::discount(normal, withheld, true)
    }

    fn plan(
        &self,
        market: u32,
        quantity: i128,
        gross: u64,
        fee: u64,
        stress_bps: u16,
    ) -> Result<Fill> {
        use crate::risk::{funded_units, portfolio_funded};
        let ix = self
            .legs
            .binary_search_by_key(&market, |row| row.0)
            .map_err(|_| Error::IncompletePortfolio)?;
        let (_, old, snapshot) = self.legs[ix];
        let fraction = self.funded_fraction.into();
        let before = portfolio_funded(
            funded_units(self.cash.into(), fraction)?,
            self.reserved.into(),
            self.legs,
        )?;
        let cash = self
            .cash
            .checked_sub(fee)
            .filter(|c| *c >= self.reserved)
            .ok_or(Error::Debt)?;
        let position =
            old.fill_notional(quantity, i128::from(gross) * crate::SCALE, snapshot.index)?;
        if position.q.abs() > i128::from(self.base_limit) {
            return Err(Error::Bounds);
        }
        let mut post = self.legs.to_vec();
        post[ix].1 = position;
        let after = portfolio_funded(
            funded_units(cash.into(), fraction)?,
            self.reserved.into(),
            &post,
        )?;
        let reduces = old.q * position.q >= 0 && position.q.abs() < old.q.abs();
        let restricted = !self.restricted_markets.is_empty();
        if restricted && !reduces {
            return Err(Error::Minimum);
        }
        let stress = if reduces {
            0
        } else {
            crate::ceil_div(
                position.q.abs() * snapshot.price * i128::from(stress_bps),
                crate::SCALE * crate::BPS,
            )?
        };
        if !after.admits(i128::from(self.extra_risk_reservation) + stress)? {
            if !reduces
                || after.surplus_bps < before.surplus_bps
                || after.equity.min(0) < before.equity.min(0)
                || after.eligible.min(0) < before.eligible.min(0)
            {
                return Err(Error::Minimum);
            }
            if restricted {
                let prior = self.monitored_health(self.legs, before)?;
                let next = self.monitored_health(&post, after)?;
                if next.conservative_surplus_bps < prior.conservative_surplus_bps
                    || next.conservative_equity.min(0) < prior.conservative_equity.min(0)
                {
                    return Err(Error::Minimum);
                }
            }
        }
        Ok(Fill {
            position,
            cash,
            before,
            after,
        })
    }
}

pub struct Fills<const N: usize> {
    pub totals: RouteTotals,
    pub trader: Fill,
    pub makers: [Option<Fill>; N],
}

/// Pure post-route plan. The loader must authenticate registrations and complete
/// portfolio snapshots. No plan, depth or financial mutation escapes a refusal.
pub fn plan_route<const N: usize>(
    market: u32,
    maker_stress_bps: u16,
    limits: &Limits<N>,
    quotes: [Quote; N],
    trader: Participant<'_>,
    makers: [Participant<'_>; N],
) -> Result<Fills<N>> {
    crate::bounded(i128::from(maker_stress_bps), 0, crate::BPS)?;
    let totals = limits.check(quotes)?;
    let side = if limits.buy { 1 } else { -1 };
    let trade = trader.plan(
        market,
        side * i128::from(limits.quantity),
        totals.gross_atoms,
        totals.fee_atoms,
        0,
    )?;
    let index = trader
        .legs
        .binary_search_by_key(&market, |row| row.0)
        .map_err(|_| Error::IncompletePortfolio)?;
    let snapshot = trader.legs[index].2;
    let mut plans = [None; N];
    for (i, maker) in makers.iter().enumerate() {
        if maker.id == trader.id || makers[..i].iter().any(|other| other.id == maker.id) {
            return Err(Error::Restricted);
        }
        if quotes[i].lots == 0 {
            continue;
        }
        let ix = maker
            .legs
            .binary_search_by_key(&market, |row| row.0)
            .map_err(|_| Error::IncompletePortfolio)?;
        if maker.legs[ix].2 != snapshot {
            return Err(Error::IncompletePortfolio);
        }
        plans[i] = Some(maker.plan(
            market,
            -side * i128::from(quotes[i].lots),
            quotes[i].gross_atoms,
            0,
            maker_stress_bps,
        )?);
    }
    Ok(Fills {
        totals,
        trader: trade,
        makers: plans,
    })
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum OrderKind {
    Best,
    Explicit,
    BestOfMenu,
    MakerUnwind,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub struct Domain {
    pub genesis: [u8; 32],
    pub clearing: [u8; 32],
    pub collateral_domain: [u8; 32],
    pub signature_version: u16,
    pub kind: OrderKind,
}

#[derive(Clone, Copy)]
pub struct OrderGuard {
    pub domain: Domain,
    pub sequence: u64,
    pub generation: u64,
    pub nonce: u64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
}

#[derive(Clone, Copy)]
pub struct Publication {
    pub slot: u64,
    pub time: i64,
}

/// One age bound requires both clocks to pass.
#[derive(Clone, Copy)]
pub struct AgeLimit {
    pub slots: u64,
    pub seconds: i64,
}

#[derive(Clone, Copy)]
pub struct FreshnessProfile {
    pub oracle: AgeLimit,
    pub quote: AgeLimit,
    pub report: AgeLimit,
}

pub const LOCAL_DEV_RELAXED: FreshnessProfile = FreshnessProfile {
    oracle: AgeLimit {
        slots: 4_000,
        seconds: 600,
    },
    quote: AgeLimit {
        slots: 800,
        seconds: 120,
    },
    report: AgeLimit {
        slots: 800,
        seconds: 120,
    },
};

impl Publication {
    pub fn within(self, now: Self, age: AgeLimit) -> bool {
        self.live(now, age.slots, age.seconds)
    }
    pub fn live(self, now: Self, max_slots: u64, max_seconds: i64) -> bool {
        max_seconds >= 0
            && self.time >= 0
            && now
                .slot
                .checked_sub(self.slot)
                .is_some_and(|age| age <= max_slots)
            && now
                .time
                .checked_sub(self.time)
                .is_some_and(|age| (0..=max_seconds).contains(&age))
    }
}

pub const SIGNATURE_VERSION: u16 = if cfg!(feature = "unified") {
    7
} else if cfg!(feature = "durable-intents") {
    6
} else if cfg!(feature = "cross-sessions") {
    5
} else if cfg!(feature = "collective-pages") {
    4
} else if cfg!(feature = "exact-lane-cash") {
    3
} else if cfg!(feature = "fine-index") {
    2
} else {
    1
};

impl OrderGuard {
    /// The adapter supplies authenticated stored identity and canonical clock. Due
    /// funding must be finalized before either an explicit or a best-route mutation.
    pub fn verify(
        self,
        expected: Domain,
        sequence: u64,
        generation: u64,
        nonce: u64,
        now: Publication,
        oracle: Publication,
        next_funding_time: i64,
    ) -> Result<()> {
        if expected.signature_version != SIGNATURE_VERSION
            || self.domain != expected
            || self.sequence != sequence
            || self.generation != generation
            || self.nonce != nonce
            || self.generation == 0
            || now.slot >= self.expiry_slot
            || now.time >= self.expiry_time
            || now.time >= next_funding_time
            || !oracle.within(now, LOCAL_DEV_RELAXED.oracle)
        {
            return Err(Error::Restricted);
        }
        Ok(())
    }
    pub fn local_quote_live(now: Publication, quote: Publication) -> bool {
        quote.within(now, LOCAL_DEV_RELAXED.quote)
    }
}

#[cfg(test)]
mod guard_tests {
    use super::*;
    #[test]
    fn both_age_limits_are_inclusive_in_local_and_strict_test_profiles() {
        let published = Publication { slot: 10, time: 10 };
        for limit in [
            LOCAL_DEV_RELAXED.oracle,
            LOCAL_DEV_RELAXED.quote,
            LOCAL_DEV_RELAXED.report,
            AgeLimit {
                slots: 40,
                seconds: 5,
            },
            AgeLimit {
                slots: 80,
                seconds: 10,
            },
        ] {
            let end = Publication {
                slot: 10 + limit.slots,
                time: 10 + limit.seconds,
            };
            assert!(published.within(end, limit));
            assert!(!published.within(
                Publication {
                    slot: end.slot + 1,
                    ..end
                },
                limit
            ));
            assert!(!published.within(
                Publication {
                    time: end.time + 1,
                    ..end
                },
                limit
            ));
        }
    }

    #[test]
    fn structural_funding_and_freshness_guards_are_independent() {
        let domain = Domain {
            genesis: [1; 32],
            clearing: [2; 32],
            collateral_domain: [3; 32],
            signature_version: SIGNATURE_VERSION,
            kind: OrderKind::Best,
        };
        let order = OrderGuard {
            domain,
            generation: 4,
            sequence: 8,
            nonce: 2,
            expiry_slot: 5000,
            expiry_time: 1000,
        };
        let now = Publication {
            slot: 4500,
            time: 700,
        };
        let oracle = Publication {
            slot: 500,
            time: 100,
        };
        let check = |domain, generation, nonce, next| {
            order.verify(domain, 8, generation, nonce, now, oracle, next)
        };
        assert!(check(domain, 4, 2, 701).is_ok());
        assert!(check(
            Domain {
                signature_version: if SIGNATURE_VERSION == 1 { 2 } else { 1 },
                ..domain
            },
            4,
            2,
            701
        )
        .is_err());
        assert!(check(domain, 4, 2, 700).is_err());
        assert!(check(domain, 5, 2, 701).is_err());
        assert!(check(domain, 4, 1, 701).is_err());
        assert!(check(
            Domain {
                kind: OrderKind::Explicit,
                ..domain
            },
            4,
            2,
            701
        )
        .is_err());
        assert!(check(
            Domain {
                genesis: [9; 32],
                ..domain
            },
            4,
            2,
            701
        )
        .is_err());
        assert!(OrderGuard::local_quote_live(
            now,
            Publication {
                slot: 3700,
                time: 580
            }
        ));
        for stale in [
            Publication {
                slot: 3699,
                time: 580,
            },
            Publication {
                slot: 3700,
                time: 579,
            },
            Publication {
                slot: 4501,
                time: 700,
            },
        ] {
            assert!(!OrderGuard::local_quote_live(now, stale));
        }
    }
}

#[cfg(any(test, kani))]
mod restricted_reductions {
    use super::Participant;
    use crate::{risk::Snapshot, Error, Position, SCALE};

    // Each case compares the participant plan with whole-atom cash and exact half-atom maintenance.
    fn sell_one(
        cash: u64,
        lots: i128,
        entry: i128,
        mark: i128,
        price: u64,
    ) -> crate::Result<super::Fill> {
        let snapshot = Snapshot {
            price: mark * SCALE,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let legs = [(
            1,
            Position::default().fill(lots, entry * SCALE, 0)?,
            snapshot,
        )];
        Participant {
            id: [0; 32],
            cash,
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            base_limit: 10,
            restricted_markets: &[1],
            legs: &legs,
        }
        .plan(1, -1, price, 1, 0)
    }

    #[test]
    fn active_lane_fraction_offsets_own_debt_against_rounded_admission() {
        let s = Snapshot {
            price: 100 * SCALE,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let p = Position {
            funding: -4 * SCALE / 10,
            ..Position::default()
        };
        let rows = [(1, p, s)];
        let lane = Participant {
            id: [1; 32],
            cash: 10,
            funded_fraction: (6 * SCALE / 10) as u64,
            reserved: 0,
            extra_risk_reservation: 0,
            base_limit: 2,
            restricted_markets: &[],
            legs: &rows,
        };
        let fill = lane.plan(1, 1, 100, 0, 0).unwrap();
        assert_eq!(
            (fill.after.eligible, fill.after.initial_atoms),
            (102 * SCALE / 10, 10)
        );
        assert_eq!(
            Participant {
                funded_fraction: 0,
                ..lane
            }
            .plan(1, 1, 100, 0, 0),
            Err(Error::Minimum)
        );
        let higher = [(
            1,
            p,
            Snapshot {
                price: 100 * SCALE + crate::PRICE_QUANTUM,
                ..s
            },
        )];
        assert_eq!(
            Participant {
                legs: &higher,
                ..lane
            }
            .plan(1, 1, 100, 0, 0),
            Err(Error::Minimum)
        );
        assert_eq!(
            Participant {
                funded_fraction: SCALE as u64,
                ..lane
            }
            .plan(1, 1, 100, 0, 0),
            Err(Error::Bounds)
        );
    }

    #[test]
    fn funded_close_and_both_below_margin_valuations() {
        let closed = sell_one(100, 1, 100, 100, 94).unwrap();
        assert_eq!(
            (closed.cash, closed.position.trading, closed.after.eligible),
            (99, -6 * SCALE, 93 * SCALE)
        );
        assert!(closed.after.surplus_bps < closed.before.surplus_bps);
        assert_eq!(sell_one(1, 2, 1, 10, 12), Err(Error::Minimum));
        let partial = sell_one(1, 2, 1, 30, 30).unwrap();
        assert_eq!(
            (
                partial.cash,
                partial.position.q,
                partial.after.initial_atoms
            ),
            (0, 1, 3)
        );
        assert_eq!(sell_one(100, -1, 100, 100, 100), Err(Error::Minimum));
    }

    #[cfg(kani)]
    #[kani::proof]
    #[kani::unwind(5)]
    fn k20_restricted_voluntary_reduction() {
        let cash = u64::from(kani::any::<u8>() % 16) + 1;
        let mark: u64 = if kani::any() { 10 } else { 30 };
        let price = mark + u64::from(kani::any::<bool>()) * 2;
        let result = sell_one(cash, 2, 1, i128::from(mark), price);
        // Remaining positive ETH profit has zero value under the Pending policy.
        // Post cash is cash-1. Closing one lot releases mark/20 atoms of exact MM.
        let funded = cash - 1 >= mark / 10;
        let improves_both = mark >= 20;
        assert_eq!(result.is_ok(), funded || improves_both);
        kani::cover!(
            funded && !improves_both && result.is_ok(),
            "funded close tolerates lower monitored surplus"
        );
        kani::cover!(
            !funded && improves_both && result.is_ok(),
            "below IM and improving both valuations"
        );
        kani::cover!(
            !funded && !improves_both && price > mark && result.is_err(),
            "face health improves while monitored health deteriorates"
        );
    }
}
