//! Bounded research profile. Never loaded by release clearing.
use r02_admission::{benchmark::candidate, net, Row};
use rivalt_v03_core::{
    risk::Snapshot,
    routing::{plan_route, Execution, Fill, Limits, Participant, Quote},
    Error, Position, Result, SCALE,
};

pub use rivalt_v03_core::Error as FinancialError;

pub const MAX_Q: u64 = 32;
pub const MAX_GROSS: u64 = 65_535;
pub const STRESS: u16 = 200;

pub fn snapshot() -> Snapshot {
    Snapshot {
        price: 1000 * SCALE,
        index: 3,
        initial_bps: 1000,
        maintenance_bps: 500,
    }
}

/// Fixture fields are transported in this order by the host reference script.
#[derive(Clone, Copy)]
pub struct Spec(pub [i64; 8]); // lots, cash, reserved, hundredths of atom, trading atoms, rows, effective base cap, restricted
impl Spec {
    pub fn rows(self) -> Vec<Row> {
        let [q, _, _, _, credit, width, _, _] = self.0;
        (0..width)
            .map(|i| {
                let lots = if i == 0 {
                    q
                } else if i % 3 == 0 {
                    1
                } else {
                    0
                };
                let mut p = Position::default();
                if lots != 0 {
                    p = p
                        .fill(lots.into(), (if i == 0 { 999 } else { 47 }) * SCALE, 1)
                        .unwrap();
                }
                p.trading = i128::from(if i == 0 { credit } else { i % 7 - 3 }) * SCALE;
                let m = if i == 0 {
                    snapshot()
                } else {
                    Snapshot {
                        price: 47 * SCALE,
                        ..snapshot()
                    }
                };
                (i as u32, p, m)
            })
            .collect()
    }
    pub fn party(self, id: u8, rows: &[Row]) -> Participant<'_> {
        let [_, cash, res, fraction, _, _, cap, restricted] = self.0;
        Participant {
            id: [id; 32],
            cash: cash as u64,
            reserved: res as u64,
            funded_fraction: (i128::from(fraction) * SCALE / 100) as u64,
            extra_risk_reservation: 0,
            base_limit: cap as u64,
            restricted_markets: if restricted != 0 { &[0] } else { &[] },
            legs: rows,
        }
    }
}
pub fn fee(gross: u64) -> u64 {
    gross.div_ceil(5000)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Leg {
    pub id: u8,
    pub lots: u64,
    pub gross: u64,
}
pub fn limits(buy: bool, g: u64, fee_limit: u64, net_limit: u64) -> Result<(u64, u64)> {
    if g == 0 || g > MAX_GROSS {
        return Err(Error::Bounds);
    }
    let f = fee(g);
    let n = if buy { g + f } else { g - f };
    if f > fee_limit || (if buy { n > net_limit } else { n < net_limit }) {
        return Err(Error::Minimum);
    }
    Ok((f, n))
}
/// One-sided decompositions use the actual release planner and a bounded,
/// fully funded opposite participant. The mirror is discarded in full.
#[inline(never)]
pub fn authoritative(p: Participant, maker: bool, buy: bool, q: u64, g: u64) -> Result<Fill> {
    if q == 0 || q > MAX_Q || g == 0 || g > MAX_GROSS || p.id == [255; 32] {
        return Err(Error::Bounds);
    }
    let reference = [(0, Position::default(), snapshot())];
    let mirror = Spec([0, 1_000_000, 0, 0, 0, 1, 32, 0]).party(255, &reference);
    let (t, m) = if maker { (mirror, p) } else { (p, mirror) };
    let c = candidate(1);
    let limit = Limits {
        candidates: [c],
        buy,
        quantity: q,
        all_in: if buy { u64::MAX } else { 0 },
        max_fee: u64::MAX,
        execution: Execution::Explicit([q]),
    };
    let f = plan_route(
        0,
        STRESS,
        &limit,
        [Quote {
            candidate: c,
            live: true,
            lots: q,
            gross_atoms: g,
        }],
        t,
        [m],
    )?;
    Ok(if maker {
        f.makers[0].unwrap()
    } else {
        f.trader
    })
}

fn totals(legs: &[Leg], q: u64) -> Result<u64> {
    if q == 0 || q > MAX_Q || legs.is_empty() || legs.len() > 4 {
        return Err(Error::Bounds);
    }
    let mut size = 0;
    let mut gross = 0;
    for (i, l) in legs.iter().enumerate() {
        if l.lots == 0
            || l.lots > q
            || l.gross == 0
            || l.gross > MAX_GROSS
            || (i > 0 && legs[i - 1].id >= l.id)
        {
            return Err(Error::Bounds);
        }
        size += l.lots;
        gross += l.gross;
    }
    if size != q || gross > MAX_GROSS {
        return Err(Error::Bounds);
    }
    Ok(gross)
}
/// Exact two-leg release plan for one/two active makers; generalized research
/// composition computes one funded trader fee and one independent transition per maker.
#[inline(never)]
pub fn winner(
    buy: bool,
    q: u64,
    fee_limit: u64,
    net_limit: u64,
    trader: Participant,
    makers: &[Participant],
    legs: &[Leg],
) -> Result<(Fill, Vec<Fill>)> {
    let g = totals(legs, q)?;
    let (f, _) = limits(buy, g, fee_limit, net_limit)?;
    if legs.len() != makers.len() {
        return Err(Error::Bounds);
    }
    for (i, m) in makers.iter().enumerate() {
        if m.id == trader.id
            || makers[..i].iter().any(|old| old.id == m.id)
            || m.id != [legs[i].id; 32]
        {
            return Err(Error::Restricted);
        }
        if m.legs.first().map(|r| (r.0, r.2)) != Some((0, snapshot())) {
            return Err(Error::IncompletePortfolio);
        }
    }
    if trader.legs.first().map(|r| (r.0, r.2)) != Some((0, snapshot())) {
        return Err(Error::IncompletePortfolio);
    }
    let (t, ms) = match legs.len() {
        1 => small(buy, q, fee_limit, net_limit, trader, [makers[0]], [legs[0]])?,
        2 => small(
            buy,
            q,
            fee_limit,
            net_limit,
            trader,
            [makers[0], makers[1]],
            [legs[0], legs[1]],
        )?,
        _ => {
            let t = authoritative(trader, false, buy, q, g)?;
            let mut ms = Vec::with_capacity(legs.len());
            for (m, l) in makers.iter().zip(legs) {
                ms.push(authoritative(*m, true, buy, l.lots, l.gross)?);
            }
            (t, ms)
        }
    };
    let (mut quantity, mut cash, mut claims) = (0, i128::from(f), 0);
    for (p, fill) in std::iter::once((&trader, &t)).chain(makers.iter().zip(&ms)) {
        let (_, old, s) = p.legs[0];
        quantity += fill.position.q - old.q;
        cash += i128::from(fill.cash) - i128::from(p.cash);
        claims += net(fill.position, s) - net(old, s);
    }
    if (quantity, cash, claims) != (0, 0, 0) {
        return Err(Error::Arithmetic);
    }
    Ok((t, ms))
}
#[inline(never)]
fn small<const N: usize>(
    buy: bool,
    q: u64,
    fee_limit: u64,
    net_limit: u64,
    trader: Participant,
    makers: [Participant; N],
    legs: [Leg; N],
) -> Result<(Fill, Vec<Fill>)> {
    let cs = legs.map(|l| candidate(u32::from(l.id)));
    let exact = legs.map(|l| l.lots);
    let l = Limits {
        candidates: cs,
        buy,
        quantity: q,
        all_in: net_limit,
        max_fee: fee_limit,
        execution: Execution::Explicit(exact),
    };
    let quotes = core::array::from_fn(|i| Quote {
        candidate: cs[i],
        live: true,
        lots: exact[i],
        gross_atoms: legs[i].gross,
    });
    let f = plan_route(0, STRESS, &l, quotes, trader, makers)?;
    Ok((f.trader, f.makers.into_iter().flatten().collect()))
}

/// Canonical economic ordering within the exact authorized set. Same maker IDs are in ascending order.
pub fn better(buy: bool, net: u64, alloc: &[u8], old_net: u64, old: &[u8]) -> bool {
    if net != old_net {
        return if buy { net < old_net } else { net > old_net };
    }
    let n = alloc.iter().filter(|q| **q != 0).count();
    let m = old.iter().filter(|q| **q != 0).count();
    if n != m {
        return n < m;
    }
    let membership = alloc
        .iter()
        .map(|z| *z != 0)
        .cmp(old.iter().map(|z| *z != 0));
    if !membership.is_eq() {
        return membership.is_gt();
    }
    alloc > old
}
