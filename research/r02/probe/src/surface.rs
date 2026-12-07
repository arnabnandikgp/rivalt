//! Published marginal prices by lot. The authorizing account belongs to the gateway.
use super::*;
use pinocchio::{
    cpi::set_return_data,
    sysvars::{clock::Clock, Sysvar},
};

const HEAD: usize = 184;
const TAG: &[u8; 8] = b"R02SUR02";
const MAX_REGIONS: usize = 64;
const MAX_PRICE: u64 = 1_000_000_000;

fn word(b: &[u8], offset: usize) -> u64 {
    u64::from(u32::from_le_bytes(
        b[offset..offset + 4].try_into().unwrap(),
    ))
}

// Ladder levels encode exclusive end and offset. Affine regions add the per-lot slope.
struct Shape<'a> {
    sparse: bool,
    bids: &'a [u8],
    asks: &'a [u8],
    stride: usize,
}
impl<'a> Shape<'a> {
    fn decode(kind: u8, bids: u8, asks: u8, bytes: &'a [u8]) -> Result<Self, ProgramError> {
        require(
            (kind <= 1 || (cfg!(feature = "routing") && kind == 2))
                && (1..=64).contains(&bids)
                && (1..=64).contains(&asks),
            60,
        )?;
        let stride = if kind == 1 { 12 } else { 8 };
        let split = usize::from(bids) * stride;
        let end = split + usize::from(asks) * stride;
        require(bytes.len() >= end, 60)?;
        Ok(Self {
            sparse: kind == 2,
            bids: &bytes[..split],
            asks: &bytes[split..end],
            stride,
        })
    }
    fn byte_len(&self) -> usize {
        self.asks.len() + self.bids.len()
    }

    fn max_offset(&self, levels: &[u8]) -> Result<u64, ProgramError> {
        let mut start = 0;
        let mut previous = 0;
        for r in levels.chunks_exact(self.stride) {
            let end = word(r, 0);
            let offset = word(r, 4);
            require(end > start && end <= MAX_LOTS, 61)?;
            if self.sparse {
                previous = previous.max(offset.div_ceil(end));
                require(previous < MAX_PRICE, 61)?;
                start = end;
                continue;
            }
            require(offset >= previous, 61)?;
            let slope = if self.stride == 12 { word(r, 8) } else { 0 };
            previous = offset + slope * (end - start - 1);
            require(previous < MAX_PRICE, 61)?;
            start = end;
        }
        Ok(previous)
    }
}

struct Cursor<'a> {
    levels: &'a [u8],
    stride: usize,
    start: u64,
    consumed: u64,
    walked: u64,
    offsets: u64,
}
impl<'a> Cursor<'a> {
    fn new(levels: &'a [u8], stride: usize, consumed: u64) -> Self {
        let mut c = Self {
            levels,
            stride,
            start: 0,
            consumed,
            walked: 0,
            offsets: 0,
        };
        while !c.levels.is_empty() && word(c.levels, 0) <= consumed {
            c.advance();
        }
        c
    }
    fn advance(&mut self) {
        self.start = word(self.levels, 0);
        self.levels = &self.levels[self.stride..];
    }
    // Sorted unique sizes allow a single walk of the active side. Increasing the request size
    // adds marginal lots from the same original position, without committing any consumption.
    fn gross(&mut self, q: u64, anchor: u64, ask: bool, cap: u64) -> Option<u64> {
        if q > cap {
            return None;
        }
        while self.walked < q {
            if self.levels.is_empty() {
                return None;
            }
            let head = self.consumed + self.walked;
            let end = word(self.levels, 0);
            let count = (end - head).min(q - self.walked);
            let slope = if self.stride == 12 {
                word(self.levels, 8)
            } else {
                0
            };
            let first = word(self.levels, 4) + slope * (head - self.start);
            let last = first + slope * (count - 1);
            self.offsets += count * (first + last) / 2;
            self.walked += count;
            if head + count == end {
                self.advance();
            }
        }
        Some(if ask {
            anchor * q + self.offsets
        } else {
            anchor * q - self.offsets
        })
    }
}

fn account(data: &[u8]) -> ProgramResult {
    require(
        data.len() >= HEAD && data.len() <= HEAD + 2 * MAX_REGIONS * 12,
        62,
    )
}
fn check_anchor(anchor: u64, lower: u64, upper: u64) -> ProgramResult {
    require((lower..=upper).contains(&anchor), 63)
}

pub fn dispatch(id: &Pubkey, a: &[AccountInfo], ix: &[u8], governance: &Pubkey) -> ProgramResult {
    match ix[0] {
        8 => {
            let [gov, owner, updater, lane, pubn] = a else {
                return Err(ProgramError::NotEnoughAccountKeys);
            };
            require(
                gov.key() == governance
                    && gov.is_signer()
                    && owner.is_signer()
                    && lane.is_owned_by(id)
                    && lane.is_writable()
                    && pubn.is_signer()
                    && pubn.is_owned_by(id)
                    && pubn.is_writable(),
                64,
            )?;
            let mut l = lane.try_borrow_mut_data()?;
            let mut p = pubn.try_borrow_mut_data()?;
            account(&p)?;
            require(
                l.len() == LANE
                    && &l[..8] == b"R02LANE1"
                    && &l[8..40] == owner.key()
                    && l[112..] == [0; 32]
                    && p.iter().all(|v| *v == 0),
                64,
            )?;
            p[..8].copy_from_slice(TAG);
            key(&mut p, 8, lane.key());
            key(&mut p, 40, owner.key());
            key(&mut p, 72, updater.key());
            key(&mut l, 112, pubn.key());
            publish(&mut p, ix)
        }
        9 | 10 => {
            let [actor, pubn] = a else {
                return Err(ProgramError::NotEnoughAccountKeys);
            };
            require(
                actor.is_signer() && pubn.is_owned_by(id) && pubn.is_writable(),
                65,
            )?;
            let mut p = pubn.try_borrow_mut_data()?;
            account(&p)?;
            require(
                &p[..8] == TAG && ix.len() >= 9 && num(ix, 1) == num(&p, 112),
                65,
            )?;
            if ix[0] == 9 {
                require(actor.key() == &p[40..72], 65)?;
                publish(&mut p, ix)
            } else {
                require(
                    ix.len() == 17 && (actor.key() == &p[40..72] || actor.key() == &p[72..104]),
                    65,
                )?;
                let anchor = num(ix, 9);
                check_anchor(anchor, num(&p, 144), num(&p, 152))?;
                stamp(&mut p, anchor)
            }
        }
        _ => observe(id, a, ix),
    }
}

fn stamp(p: &mut [u8], anchor: u64) -> ProgramResult {
    let next = num(p, 112)
        .checked_add(1)
        .ok_or(ProgramError::ArithmeticOverflow)?;
    put(p, 104, anchor);
    put(p, 112, next);
    put(p, 120, Clock::get()?.slot);
    Ok(())
}

fn publish(p: &mut [u8], ix: &[u8]) -> ProgramResult {
    require(ix.len() >= 44 && num(ix, 1) == num(p, 112), 65)?;
    let shape = Shape::decode(ix[41], ix[42], ix[43], &ix[44..])?;
    require(
        ix.len() == 44 + shape.byte_len() && shape.byte_len() <= p.len() - HEAD,
        60,
    )?;
    let ttl = num(ix, 17);
    let long = num(ix, 25);
    let short = num(ix, 33);
    require(
        (1..=100000).contains(&ttl) && long <= MAX_LOTS && short <= MAX_LOTS,
        61,
    )?;
    let lower = shape.max_offset(shape.bids)? + 1;
    let upper = MAX_PRICE - shape.max_offset(shape.asks)?;
    let anchor = num(ix, 9);
    check_anchor(anchor, lower, upper)?;
    let epoch = num(p, 136)
        .checked_add(1)
        .ok_or(ProgramError::ArithmeticOverflow)?;
    put(p, 128, ttl);
    put(p, 136, epoch);
    put(p, 144, lower);
    put(p, 152, upper);
    put(p, 160, long);
    put(p, 168, short);
    p[176..179].copy_from_slice(&ix[41..44]);
    p[HEAD..HEAD + shape.byte_len()].copy_from_slice(&ix[44..]);
    p[HEAD + shape.byte_len()..].fill(0);
    stamp(p, anchor)
}

pub(super) fn observe(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    let [trader, lane, pubn] = a else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    require(
        trader.is_signer()
            && !lane.is_writable()
            && !pubn.is_writable()
            && !lane.is_signer()
            && !pubn.is_signer()
            && lane.is_owned_by(id)
            && pubn.is_owned_by(id)
            && ix.len() >= 76
            && ix[2] <= 1
            && ix[3] == 0,
        66,
    )?;
    sizes(&ix[76..], usize::from(ix[1]), num(ix, 36))?;
    let l = lane.try_borrow_data()?;
    let p = pubn.try_borrow_data()?;
    account(&p)?;
    require(
        l.len() == LANE
            && &l[..8] == b"R02LANE1"
            && &l[112..] == pubn.key()
            && &p[..8] == TAG
            && &p[8..40] == lane.key()
            && p[40..72] == l[8..40],
        66,
    )?;
    let now = Clock::get()?.slot;
    require(
        num(ix, 4) == 1
            && num(ix, 12) == num(&l, 104)
            && num(ix, 20) == num(&l, 96)
            && num(ix, 28) == num(&p, 136)
            && num(ix, 36) <= 2 * MAX_LOTS
            && now <= num(ix, 52)
            && now
                .checked_sub(num(&p, 120))
                .is_some_and(|age| age <= num(&p, 128)),
        67,
    )?;
    let shape = Shape::decode(p[176], p[177], p[178], &p[HEAD..])?;
    let ask = ix[2] == 0;
    let inventory = num(&l, 72) as i64;
    let used = num(&l, if ask { 88 } else { 80 });
    let cap = if ask {
        num(&p, 168) as i64 + inventory
    } else {
        num(&p, 160) as i64 - inventory
    };
    let levels = if ask { shape.asks } else { shape.bids };
    let mut cursor = Cursor::new(levels, shape.stride, used);
    if ix[0] == 12 {
        set_return_data(&cursor.start.to_le_bytes());
        return Ok(());
    }
    if ix[0] == 13 {
        set_return_data(&shape.max_offset(levels)?.to_le_bytes());
        return Ok(());
    }
    let anchor = num(&p, 104);
    let mut result = Vec::with_capacity(8 + usize::from(ix[1]) * POINT);
    result.extend_from_slice(&now.to_le_bytes());
    for q in ix[76..].chunks_exact(8) {
        let lots = num(q, 0);
        let amount = if shape.sparse {
            let depth = word(levels, levels.len() - shape.stride);
            if lots > cap.max(0) as u64 || lots > depth.saturating_sub(used) {
                None
            } else {
                levels
                    .chunks_exact(shape.stride)
                    .find(|r| word(r, 0) == lots)
                    .map(|r| {
                        let offset = word(r, 4);
                        if ask {
                            anchor * lots + offset
                        } else {
                            anchor * lots - offset
                        }
                    })
            }
        } else {
            cursor.gross(lots, anchor, ask, cap.max(0) as u64)
        };
        result.extend_from_slice(q);
        result.extend_from_slice(&amount.unwrap_or(0).to_le_bytes());
        result.extend_from_slice(&[u8::from(amount.is_none()), 0, 0, 0, 0, 0, 0, 0]);
    }
    set_return_data(&result);
    Ok(())
}

#[cfg(any(test, kani))]
#[path = "surface_checks.rs"]
mod checks;
