//! Owner-published marginal prices. All sizes are whole lots and all prices are whole quote atoms.
use crate::{QuoteError, QuoteResult};
use anchor_lang::prelude::*;
use rivalt_v03_core::MAX_LOTS;

const MAX_PRICE: u64 = 1_000_000_000;
pub const MAX_REGIONS: usize = 64;

#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, Clone, Copy, Debug, IdlType)]
pub struct FirmRegion {
    pub end: u32,
    pub offset: u32,
    pub slope: u32,
}

#[derive(AnchorSerialize, AnchorDeserialize, InitSpace, Clone, Debug, IdlType)]
pub struct BindingTerms {
    /// 1 = ladder, 2 = piecewise-affine marginal spline.
    pub family: u8,
    pub ttl_slots: u16,
    pub long_cap: u64,
    pub short_cap: u64,
    #[max_len(64)]
    pub bids: Vec<FirmRegion>,
    #[max_len(64)]
    pub asks: Vec<FirmRegion>,
}

impl BindingTerms {
    /// Validate the complete surface only on structural publication. The cached interval
    /// allows an updater to move the anchor while preserving both sides' price bounds.
    pub fn anchor_interval(&self) -> QuoteResult<(u64, u64)> {
        if !matches!(self.family, 1 | 2)
            || !(1..=800).contains(&self.ttl_slots)
            || self.long_cap > MAX_LOTS as u64
            || self.short_cap > MAX_LOTS as u64
            || self.asks.is_empty() && self.bids.is_empty()
        {
            return Err(QuoteError::Bounds);
        }
        let outward = |regions: &[FirmRegion]| {
            if regions.len() > MAX_REGIONS {
                return Err(QuoteError::Bounds);
            }
            let mut start = 0;
            let mut previous = 0;
            for region in regions {
                let end = u64::from(region.end);
                if end <= start
                    || end > MAX_LOTS as u64
                    || u64::from(region.offset) < previous
                    || self.family == 1 && region.slope != 0
                {
                    return Err(QuoteError::Bounds);
                }
                previous = u64::from(region.offset) + u64::from(region.slope) * (end - start - 1);
                start = end;
            }
            Ok(previous)
        };
        let lower = outward(&self.bids)? + 1;
        let upper = MAX_PRICE
            .checked_sub(outward(&self.asks)?)
            .ok_or(QuoteError::Bounds)?;
        if lower > upper {
            return Err(QuoteError::Bounds);
        }
        Ok((lower, upper))
    }

    /// For authenticated validated terms. All alternatives start at the same pretrade depth.
    pub fn quote(
        &self,
        anchor: u64,
        buy: bool,
        inventory: i64,
        consumed: u64,
        lots: u64,
    ) -> QuoteResult<u64> {
        let (regions, room) = if buy {
            (
                &self.asks,
                i128::from(self.short_cap) + i128::from(inventory),
            )
        } else {
            (
                &self.bids,
                i128::from(self.long_cap) - i128::from(inventory),
            )
        };
        let end = consumed.checked_add(lots).ok_or(QuoteError::Capacity)?;
        if lots == 0
            || i128::from(lots) > room
            || end > regions.last().map_or(0, |r| u64::from(r.end))
        {
            return Err(QuoteError::Capacity);
        }
        let mut start = 0;
        let mut gross = 0u64;
        for region in regions {
            let stop = u64::from(region.end);
            let left = start.max(consumed);
            let right = stop.min(end);
            if right > left {
                let marginal = |lot: u64| {
                    let offset = u64::from(region.slope)
                        .checked_mul(lot - start)
                        .and_then(|v| v.checked_add(region.offset.into()))
                        .ok_or(QuoteError::Arithmetic)?;
                    if buy {
                        anchor.checked_add(offset)
                    } else {
                        anchor.checked_sub(offset)
                    }
                    .ok_or(QuoteError::Arithmetic)
                };
                let sum = marginal(left)?
                    .checked_add(marginal(right - 1)?)
                    .and_then(|v| v.checked_mul(right - left))
                    .ok_or(QuoteError::Arithmetic)?;
                gross = gross.checked_add(sum / 2).ok_or(QuoteError::Arithmetic)?;
            }
            if stop >= end {
                break;
            }
            start = stop;
        }
        Ok(gross)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn published_integral_matches_individual_lots_after_consumption() {
        for family in [1, 2] {
            let levels = vec![
                FirmRegion {
                    end: 3,
                    offset: 1,
                    slope: family as u32 - 1,
                },
                FirmRegion {
                    end: 9,
                    offset: 5,
                    slope: family as u32 - 1,
                },
            ];
            let mut terms = BindingTerms {
                family,
                ttl_slots: 20,
                long_cap: 8,
                short_cap: 10,
                bids: levels.clone(),
                asks: levels,
            };
            let (lo, hi) = terms.anchor_interval().unwrap();
            for anchor in [lo, 100, hi] {
                for buy in [false, true] {
                    for consumed in 0..9 {
                        for n in 1..=9 - consumed {
                            let expected: u64 = (consumed..consumed + n)
                                .map(|j| {
                                    let offset = if j < 3 {
                                        1 + j * u64::from(family - 1)
                                    } else {
                                        5 + (j - 3) * u64::from(family - 1)
                                    };
                                    if buy {
                                        anchor + offset
                                    } else {
                                        anchor - offset
                                    }
                                })
                                .sum();
                            let result = terms.quote(anchor, buy, -1, consumed, n);
                            assert_eq!(result, Ok(expected));
                        }
                    }
                }
            }
            terms.bids[1].end = 3;
            assert_eq!(terms.anchor_interval(), Err(QuoteError::Bounds));
        }
    }
}
