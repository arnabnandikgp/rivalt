//! Trader-signed, read-only BestOfMenu experiment. No release instruction invokes it.
use super::*;
use pinocchio::cpi::{get_return_data, set_return_data};
use r02_admission::{hard_domain, Portfolio};
use r02_routing::{better, limits, winner, Leg, Spec, STRESS};

fn risk_spec(n: usize) -> Spec {
    Spec([-4, 24_000, 123, 0, -3, n as i64, 64, 0])
}
fn maker_spec(q: i64) -> Spec {
    Spec([q, 8_000, 19, 33, 0, 1, 32, 0])
}
#[inline(never)]
fn quote(
    id: &Pubkey,
    accounts: &[AccountInfo],
    mut request: Vec<u8>,
    family: u8,
    points: &[u8],
    prices: &mut [u64],
) -> ProgramResult {
    if points.is_empty() {
        return Ok(());
    }
    request[0] = match family {
        0 | 1 | 4 => 11,
        2 => 2,
        _ => 3,
    };
    request[1] = points.len() as u8;
    for &z in points {
        request.extend_from_slice(&u64::from(z).to_le_bytes());
    }
    if matches!(family, 0 | 1 | 4) {
        let kind = if family == 4 { 2 } else { family };
        require(accounts[2].try_borrow_data()?.get(176) == Some(&kind), 84)?;
        super::surface::observe(id, accounts, &request)?;
    } else {
        super::gateway::query(id, accounts, &request)?;
    }
    let ret = get_return_data().ok_or(ProgramError::Custom(84))?;
    let data = ret.as_slice();
    require(
        ret.program_id() == id && data.len() == 8 + 24 * points.len(),
        84,
    )?;
    for (i, &z) in points.iter().enumerate() {
        let at = 8 + 24 * i;
        let g = num(data, at + 8);
        require(
            num(data, at) == u64::from(z) && data[at + 16] <= 1 && (g == 0) == (data[at + 16] == 1),
            84,
        )?;
        prices[usize::from(z)] = g;
    }
    Ok(())
}

pub fn run(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    require(ix.len() >= 86, 80)?;
    let (stage, n, k, width, q, p, count, work) = (
        ix[1],
        ix[2] as usize,
        ix[3] as usize,
        ix[4] as usize,
        ix[6] as usize,
        ix[7] as usize,
        ix[8] as usize,
        ix[9] as usize,
    );
    require(
        stage <= 2
            && (2..=8).contains(&n)
            && (1..=4).contains(&k)
            && k <= n
            && [1, 4, 8, 16].contains(&width)
            && (1..=32).contains(&q)
            && (1..=32).contains(&p)
            && (1..=32).contains(&count)
            && ix.len() == 86 + n + n * count,
        80,
    )?;
    // Budget exhaustion refuses the entire declared menu, including an early incumbent.
    require(work >= count, 81)?;
    let req = &ix[10..86];
    let families = &ix[86..86 + n];
    let menu = &ix[86 + n..];
    require(
        req[2] <= 1 && req[3] == 0 && num(req, 36) == q as u64 && families.iter().all(|f| *f <= 4),
        80,
    )?;
    let buy = req[2] == 0;
    let mut cursor = 0;
    let mut lanes = Vec::with_capacity(n);
    let mut specs = Vec::with_capacity(n);
    let mut slices = Vec::with_capacity(n);
    let mut market = None;
    for &f in families {
        let metas = if matches!(f, 2 | 3) { 6 } else { 3 };
        let band = a
            .get(cursor..cursor + metas)
            .ok_or(ProgramError::NotEnoughAccountKeys)?;
        cursor += metas;
        let l = &band[1];
        let d = l.try_borrow_data()?;
        require(
            band[0].is_signer()
                && band[0].key() == a[0].key()
                && l.is_owned_by(id)
                && !l.is_writable()
                && d.len() == LANE
                && &d[..8] == b"R02LANE1"
                && !lanes.contains(l.key()),
            82,
        )?;
        let m: Pubkey = d[40..72].try_into().unwrap();
        require(market.is_none_or(|v| v == m), 82)?;
        market = Some(m);
        let inventory = num(&d, 72) as i64;
        require(inventory.unsigned_abs() <= 32, 82)?;
        lanes.push(*l.key());
        specs.push(maker_spec(inventory));
        slices.push(band);
    }
    require(cursor == a.len(), 82)?;
    let domains: Vec<_> = specs
        .iter()
        .map(|s| hard_domain(s.0[0].into(), 32, buy, false, q as u64))
        .collect();
    let mut relevant = Vec::new();
    let mut bitsets = vec![0u64; n];
    for (i, v) in menu.chunks_exact(n).enumerate() {
        require(
            v.iter().map(|x| usize::from(*x)).sum::<usize>() == q
                && v.iter().filter(|x| **x != 0).count() <= k
                && !menu[..i * n].chunks_exact(n).any(|u| u == v),
            83,
        )?;
        if v.iter().enumerate().all(|(j, z)| {
            *z == 0 || domains[j].is_some_and(|(lo, hi)| (lo..=hi).contains(&u64::from(*z)))
        }) {
            for (j, z) in v.iter().enumerate() {
                if *z != 0 {
                    bitsets[j] |= 1u64 << z;
                }
            }
            relevant.push(v);
        }
    }
    let mut books = vec![vec![0u64; q + 1]; n];
    let mut points = 0;
    for j in 0..n {
        let zs: Vec<_> = (1..=q as u8)
            .filter(|z| bitsets[j] & (1u64 << z) != 0)
            .collect();
        require(zs.len() <= p, 81)?;
        points += zs.len();
        quote(id, slices[j], req.to_vec(), families[j], &zs, &mut books[j])?;
    }
    let mut words = vec![points as u64, relevant.len() as u64, 0, 0, 0, 0, 0, 0, 0];
    if stage != 0 {
        compute(
            stage, buy, q, width, req, &specs, &books, &relevant, &mut words,
        )?;
    }
    let mut data = Vec::with_capacity(words.len() * 8);
    for v in words {
        data.extend_from_slice(&v.to_le_bytes());
    }
    set_return_data(&data);
    Ok(())
}

#[inline(never)]
fn compute(
    stage: u8,
    buy: bool,
    q: usize,
    width: usize,
    req: &[u8],
    specs: &[Spec],
    books: &[Vec<u64>],
    menu: &[&[u8]],
    out: &mut Vec<u64>,
) -> ProgramResult {
    let rows: Vec<_> = specs.iter().map(|s| s.rows()).collect();
    let makers: Vec<_> = specs
        .iter()
        .enumerate()
        .map(|(j, s)| s.party(j as u8 + 1, &rows[j]))
        .collect();
    let portfolios: Vec<_> = makers
        .iter()
        .map(|m| Portfolio::prepare(*m, 0))
        .collect::<Result<_, _>>()
        .map_err(|_| ProgramError::Custom(82))?;
    let trader = risk_spec(width);
    let cross = trader.rows();
    let t = trader.party(0, &cross);
    let tc = Portfolio::prepare(t, 0).map_err(|_| ProgramError::Custom(82))?;
    let mut checks = vec![vec![None; q + 1]; makers.len()];
    let mut gross_cache = Vec::new();
    let dir = if buy { 1i128 } else { -1 };
    let mut picked: Option<&[u8]> = None;
    let mut picked_net = 0;
    let ordinary = |e: r02_routing::FinancialError| match e {
        r02_routing::FinancialError::Minimum
        | r02_routing::FinancialError::Bounds
        | r02_routing::FinancialError::Debt => Ok(false),
        _ => Err(ProgramError::Custom(82)),
    };
    for &v in menu {
        let mut gross = 0;
        let mut ok = true;
        for (i, &z) in v.iter().enumerate().filter(|(_, z)| **z != 0) {
            let g = books[i][z as usize];
            if g == 0 {
                ok = false;
                break;
            }
            gross += g;
            let cell = &mut checks[i][z as usize];
            if cell.is_none() {
                *cell = Some(
                    portfolios[i]
                        .plan(-dir * i128::from(z), g, 0, STRESS)
                        .map(|_| true)
                        .or_else(ordinary)?,
                );
                out[2] += 1;
            } else {
                out[3] += 1;
            }
            if *cell == Some(false) {
                ok = false;
                break;
            }
        }
        if !ok {
            continue;
        }
        let Ok((f, net)) = limits(buy, gross, num(req, 68), num(req, 60)) else {
            continue;
        };
        let permitted = if let Some(&(_, value)) = gross_cache.iter().find(|(g, _)| *g == gross) {
            out[5] += 1;
            value
        } else {
            let value = tc
                .plan(dir * q as i128, gross, f, 0)
                .map(|_| true)
                .or_else(ordinary)?;
            gross_cache.push((gross, value));
            out[4] += 1;
            value
        };
        if !permitted {
            continue;
        }
        out[6] += 1;
        if stage == 2 && picked.is_none_or(|old| better(buy, net, v, picked_net, old)) {
            picked = Some(v);
            picked_net = net;
        }
    }
    if stage == 2 {
        let v = picked.ok_or(ProgramError::Custom(85))?;
        let mut legs = Vec::new();
        let mut used = Vec::new();
        for (i, &z) in v.iter().enumerate().filter(|(_, z)| **z != 0) {
            legs.push(Leg {
                id: i as u8 + 1,
                lots: u64::from(z),
                gross: books[i][z as usize],
            });
            used.push(makers[i]);
        }
        let _ = winner(buy, q as u64, num(req, 68), num(req, 60), t, &used, &legs)
            .map_err(|_| ProgramError::Custom(86))?;
        out[7] = picked_net;
        out[8] = legs.len() as u64;
        out.extend(v.iter().map(|z| u64::from(*z)));
    }
    Ok(())
}
