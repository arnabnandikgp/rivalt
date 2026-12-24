//! Research host. Fixed-point recovery decision on isolated or shared equity.
//! Quantities, cash, basis, checkpoint and maintenance use Rivalt core units.
use crate::rules;
use rivalt_v03_core::{
    risk::{portfolio_funded, Snapshot},
    Position, BPS, SCALE,
};

#[derive(Clone, Debug, PartialEq)]
pub struct Source {
    pub position: Position,
    pub free: i128, // active units, not an owner-wide deposit
    pub locked: i128,
    pub payable: i128,
    pub peer: Option<(u32, Position, Snapshot)>,
}
impl Source {
    pub fn open(q: i128, entry: i128, cash: i128) -> Self {
        Self {
            position: if q == 0 {
                Position::default()
            } else {
                Position::default().fill(q, entry * SCALE, 0).unwrap()
            },
            free: cash * SCALE,
            locked: 0,
            payable: 0,
            peer: None,
        }
    }
    pub fn claim(&self, s: Snapshot) -> i128 {
        let p = self.position;
        p.open(s.price).unwrap() + p.trading + p.funding + p.checkpoint - p.q * s.index
    }
    pub fn health(&self, s: Snapshot, old_policy: bool) -> i128 {
        let mut legs = Vec::new();
        if let Some(peer) = self.peer {
            legs.push(peer);
        }
        legs.push((11, self.position, s));
        let health = portfolio_funded(self.free, 0, &legs).unwrap();
        if old_policy {
            return health.surplus_bps;
        }
        let credit = if self.peer.is_some() {
            rules::credit(
                self.locked * BPS,
                s.maintenance_bps * s.price * self.position.q.abs(),
                self.claim(s) * BPS,
            )
        } else {
            self.locked * BPS
        };
        health.surplus_bps + credit
    }
}
#[derive(Clone, Debug)]
struct Move {
    post: Source,
    active_debit: i128,
    used: i128,
    face: i128,
    remaining: i128,
}
#[derive(Clone, Debug)]
pub struct Cut {
    old: Vec<Source>,
    change: Vec<Move>,
    view: Snapshot,
    pub budget: i128,
    pub gross: i128,
    pub debt: i128,
    pub dust: i128,
    pub old_policy: bool,
}

pub fn mark(p: i128) -> Snapshot {
    Snapshot {
        price: p * SCALE,
        index: 0,
        maintenance_bps: 500,
        initial_bps: 1000,
    }
}

impl Cut {
    // One isolated debtor and a full equal-lot opposing reduction. Unique owners.
    // Peer cash is still active. Open peer loss is included once by full health.
    pub fn plan(
        rows: &[Source],
        view: Snapshot,
        pool: i128,
        pair: (usize, usize),
        old_policy: bool,
    ) -> Self {
        let (d, o) = pair;
        assert_ne!(d, o);
        assert!(rows[d].position.q != 0 && rows[d].position.q == -rows[o].position.q);
        assert!(
            rows[o].health(view, old_policy) > 0 && rows[o].position.open(view.price).unwrap() >= 0
        );
        assert_eq!(rows.iter().map(|r| r.position.q).sum::<i128>(), 0);
        assert_eq!(rows.iter().map(|r| r.claim(view)).sum::<i128>(), pool);
        let mut debt = 0;
        let mut gross = 0;
        let mut budget = pool;
        let mut change = Vec::new();
        for (i, r) in rows.iter().enumerate() {
            let mut post = r.clone();
            let v = r.claim(view);
            let active_debit = r.free.min((-v).max(0));
            let used = if old_policy {
                0
            } else {
                rules::consume(r.locked, true, -v - active_debit)
            };
            post.free -= active_debit;
            post.locked -= used;
            let unpaid = (-v - active_debit - used).max(0);
            assert_eq!(unpaid > 0, i == d);
            debt += unpaid;
            budget += active_debit + used;
            let face = v.max(0);
            gross += face;
            let remaining = if i == d || i == o { 0 } else { r.position.q };
            post.position = Position {
                q: remaining,
                basis: remaining * view.price,
                checkpoint: remaining * view.index,
                ..Position::default()
            };
            change.push(Move {
                post,
                active_debit,
                used,
                face,
                remaining,
            });
        }
        assert!(gross > 0 && debt > 0 && budget + debt == gross);
        let mut dust = budget;
        for m in &change {
            dust -= rules::award(m.face, budget, gross).unwrap();
        }
        assert!(dust >= 0);
        Self {
            old: rows.to_vec(),
            change,
            view,
            budget,
            gross,
            debt,
            dust,
            old_policy,
        }
    }
    pub fn effect(&self, i: usize) -> Source {
        let x = &self.change[i];
        let mut r = x.post.clone();
        let award = rules::award(x.face, self.budget, self.gross).unwrap();
        r.locked += award;
        if x.remaining == 0 {
            r.payable += r.locked;
            r.locked = 0
        }
        r
    }
    pub fn post(&self) -> Vec<Source> {
        let new: Vec<_> = (0..self.old.len()).map(|i| self.effect(i)).collect();
        let alloc = |r: &Source| r.free + r.locked + r.payable;
        let pool = self.old.iter().map(|r| r.claim(self.view)).sum::<i128>();
        assert_eq!(
            self.old.iter().map(alloc).sum::<i128>() + pool,
            new.iter().map(alloc).sum::<i128>() + self.dust
        );
        assert_eq!(new.iter().map(|r| r.position.q).sum::<i128>(), 0);
        assert_eq!(
            self.change
                .iter()
                .map(|m| m.used + m.active_debit)
                .sum::<i128>()
                + pool,
            self.budget
        );
        assert!(new.iter().all(|r| r.claim(self.view) == 0));
        let change_in_historical = new.iter().map(|r| r.locked + r.payable).sum::<i128>()
            - self.old.iter().map(|r| r.locked + r.payable).sum::<i128>();
        // Change in T, change in S, signed X from write-off and impairment.
        let delta_t = change_in_historical - pool;
        let delta_s = self.change.iter().map(|m| m.active_debit).sum::<i128>();
        let delta_x = -self.debt + (self.gross - (self.budget - self.dust));
        assert_eq!(delta_t - delta_s + delta_x, 0);
        new
    }
    pub fn disabled(&self, after: &[Source]) -> Vec<usize> {
        after
            .iter()
            .enumerate()
            .filter(|(_, r)| {
                (r.position.q != 0 || r.peer.is_some()) && r.health(self.view, self.old_policy) <= 0
            })
            .map(|(i, _)| i)
            .collect()
    }
}

// P prepares fully rewritten records. G retains the immutable decision and overlays
// the records until physical application. Neither may reopen on unsafe survivors.
pub struct Eager(pub Vec<Source>);
impl Eager {
    pub fn commit(&mut self, c: &Cut) -> Result<(), Vec<usize>> {
        assert_eq!(self.0, c.old);
        let next = c.post();
        let bad = c.disabled(&next);
        if !bad.is_empty() {
            return Err(bad);
        }
        self.0 = next;
        Ok(())
    }
}
pub struct Generations {
    rows: Vec<Source>,
    applied: Vec<usize>,
    pending: Vec<Cut>,
}
impl Generations {
    pub fn new(rows: Vec<Source>) -> Self {
        Self {
            applied: vec![0; rows.len()],
            rows,
            pending: vec![],
        }
    }
    pub fn get(&self, i: usize) -> Source {
        let mut r = self.rows[i].clone();
        for g in &self.pending[self.applied[i]..] {
            assert_eq!(g.old[i], r);
            r = g.effect(i);
        }
        r
    }
    pub fn apply(&mut self, i: usize) {
        self.rows[i] = self.get(i);
        self.applied[i] = self.pending.len();
    }
    pub fn redeem(&mut self, i: usize) {
        self.apply(i);
        let r = &mut self.rows[i];
        assert!(r.position.q == 0 && r.payable > 0);
        r.free += std::mem::take(&mut r.payable);
    }
    pub fn replace_flat(&mut self, i: usize, after: Source) {
        self.apply(i);
        let old = &self.rows[i];
        assert_eq!((old.position.q, old.locked, old.payable), (0, 0, 0));
        self.rows[i] = after;
    }
    pub fn commit(&mut self, c: Cut) -> Result<(), Vec<usize>> {
        assert!(self.pending.len() < 4);
        let mut bad = vec![];
        for (i, input) in c.old.iter().enumerate() {
            assert_eq!(&self.get(i), input);
            let projected = c.effect(i);
            if (projected.position.q != 0 || projected.peer.is_some())
                && projected.health(c.view, c.old_policy) <= 0
            {
                bad.push(i);
            }
        }
        if !bad.is_empty() {
            return Err(bad);
        }
        self.pending.push(c);
        Ok(())
    }
}
