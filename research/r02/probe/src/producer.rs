use super::*;
use pinocchio::{
    cpi::set_return_data,
    sysvars::{clock::Clock, Sysvar},
};

pub fn process(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    if ix.first() == Some(&1) {
        return quote(id, a, ix);
    }
    let [actor, updater, publication] = a else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    require(
        actor.is_signer()
            && publication.is_writable()
            && publication.is_owned_by(id)
            && ix.len() == 74,
        40,
    )?;
    let mut p = publication.try_borrow_mut_data()?;
    require(
        p.len() == PUBLICATION
            && num(ix, 1) <= 1_000_000
            && num(ix, 1) > 100
            && num(ix, 9) > 0
            && num(ix, 9) <= 100_000
            && ix[25] <= 2,
        41,
    )?;
    #[cfg(feature = "stepbook")]
    for side in ix[26..42].chunks_exact(8) {
        let mut end = 0;
        let mut offset = 0;
        for pair in side.chunks_exact(2) {
            require(
                pair[0] > end && pair[1] >= offset && u64::from(pair[1]) < num(ix, 1),
                48,
            )?;
            end = pair[0];
            offset = pair[1];
        }
    }
    match ix[0] {
        4 => {
            require(
                publication.is_signer() && p.iter().all(|&x| x == 0) && num(ix, 17) == 0,
                42,
            )?;
            p[..8].copy_from_slice(b"R02PUB01");
            key(&mut p, 8, actor.key());
            key(&mut p, 40, updater.key());
            put(&mut p, 104, 1);
            key(&mut p, 129, &ix[42..74]);
        }
        5 => {
            require(
                &p[..8] == b"R02PUB01"
                    && (actor.key() == &p[8..40] || actor.key() == &p[40..72])
                    && &p[40..72] == updater.key()
                    && num(ix, 17) == num(&p, 80)
                    && p[129..161] == ix[42..74],
                43,
            )?;
            if num(ix, 9) != num(&p, 96) || ix[26..42] != p[112..128] || ix[25] != p[128] {
                require(actor.key() == &p[8..40], 49)?;
                let next = num(&p, 104)
                    .checked_add(1)
                    .ok_or(ProgramError::ArithmeticOverflow)?;
                put(&mut p, 104, next);
            }
        }
        _ => return Err(ProgramError::InvalidInstructionData),
    }
    put(&mut p, 72, num(ix, 1));
    put(
        &mut p,
        80,
        num(ix, 17)
            .checked_add(1)
            .ok_or(ProgramError::ArithmeticOverflow)?,
    );
    put(&mut p, 88, Clock::get()?.slot);
    put(&mut p, 96, num(ix, 9));
    p[112..128].copy_from_slice(&ix[26..42]);
    p[128] = ix[25];
    Ok(())
}

fn quote(id: &Pubkey, a: &[AccountInfo], req: &[u8]) -> ProgramResult {
    let [publication] = a else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    require(
        !publication.is_signer()
            && !publication.is_writable()
            && publication.is_owned_by(id)
            && req.len() >= PREFIX
            && req[0] == 1
            && req[2] <= 1
            && req[3] == 0,
        44,
    )?;
    let n = req[1] as usize;
    sizes(&req[PREFIX..], n, num(req, 308))?;
    let p = publication.try_borrow_data()?;
    require(
        p.len() == PUBLICATION
            && &p[..8] == b"R02PUB01"
            && num(&p, 80) == num(req, 260)
            && p[129..161] == req[100..132],
        45,
    )?;
    require(p[128] != 1, 46)?; // Ordinary producer error fixture.
    let now = num(req, 268);
    let age = now
        .checked_sub(num(&p, 88))
        .ok_or(ProgramError::Custom(47))?;
    require(age <= num(&p, 96), 47)?;
    let ask = req[2] == 0;
    let inventory = num(req, 284) as i64;
    let used = num(req, if ask { 300 } else { 292 });
    let anchor = num(&p, 72);
    let mut out = vec![0u8; HEADER + n * POINT];
    out[..4].copy_from_slice(&[1, 0, req[1], 0]);
    key(&mut out, 4, &hash(req).to_bytes());
    if p[128] == 2 {
        out[4] ^= 1;
    } // Negative response-binding fixture.
    put(&mut out, 36, num(req, 252));
    put(&mut out, 44, num(&p, 80));
    put(&mut out, 52, num(&p, 88) + num(&p, 96));
    #[cfg(feature = "canonical")]
    let shape = {
        use maker_interface::canonical::{LiquidityShape, PriceRegion};
        let mut s = LiquidityShape {
            mode: 1,
            ttl_slots: 64,
            skew_step: 1,
            long_cap: 100,
            short_cap: 100,
            bid_count: 1,
            ask_count: 1,
            ..Default::default()
        };
        let region = PriceRegion {
            end_lots: 64,
            offset: 1,
            slope: 1,
        };
        s.bids[0] = region;
        s.asks[0] = region;
        s
    };
    #[cfg(feature = "canonical")]
    let curve =
        maker_interface::canonical::ExecutionCurve::new(&shape, anchor, req[2], inventory, used)
            .map_err(|_| ProgramError::Custom(48))?;
    #[cfg(feature = "contextual")]
    let spread = {
        let table_score: u64 = p[112..128]
            .iter()
            .enumerate()
            .map(|(i, &v)| (i as u64 + 1) * u64::from(v))
            .sum();
        1 + table_score % 7 + (age / 4).min(8)
    };
    for (i, word) in req[PREFIX..].chunks_exact(8).enumerate() {
        let z = num(word, 0);
        #[cfg(feature = "canonical")]
        let amount = match curve.quote(z) {
            Ok((g, _)) => Some(g),
            Err(maker_interface::QuoteError::Capacity) => None,
            Err(_) => return Err(ProgramError::Custom(48)),
        };
        #[cfg(feature = "contextual")]
        let amount = if !(-100..=100).contains(&inventory) || z > 64 - used.min(64) || z % 5 == 3 {
            None
        } else {
            let skew = if inventory < 0 { 2i64 } else { -2 };
            let impact = (z / 8).min(6) as i64 - if z % 7 == 0 { 4 } else { 0 };
            let marginal = anchor as i64
                + skew
                + if ask {
                    spread as i64 + impact
                } else {
                    -(spread as i64 + impact)
                };
            Some(z * u64::try_from(marginal).map_err(|_| ProgramError::Custom(48))?)
        };
        #[cfg(feature = "stepbook")]
        let amount = {
            let levels = if ask { &p[120..128] } else { &p[112..120] };
            let after = inventory + if ask { -(z as i64) } else { z as i64 };
            if used + z > u64::from(levels[6]) || (ask && after < -100) || (!ask && after > 100) {
                None
            } else {
                let mut start = 0;
                let mut gross = 0;
                for pair in levels.chunks_exact(2) {
                    let end = u64::from(pair[0]);
                    let overlap = (used + z).min(end).saturating_sub(used.max(start));
                    let offset = u64::from(pair[1]);
                    gross += overlap
                        * if ask {
                            anchor + offset
                        } else {
                            anchor - offset
                        };
                    start = end;
                }
                Some(gross)
            }
        };
        let start = HEADER + i * POINT;
        put(&mut out, start, z);
        put(&mut out, start + 8, amount.unwrap_or(0));
        out[start + 16] = u8::from(amount.is_none());
    }
    set_return_data(&out);
    Ok(())
}
