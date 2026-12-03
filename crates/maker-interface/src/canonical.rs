//! Maker price curves. Prices and depth are in whole atoms per lot and executable lots.
use super::{QuoteError, QuoteResult};
use anchor_lang::prelude::*;
use rivalt_v03_core::MAX_LOTS;

// Maximum marginal quote in whole atoms per lot (both sides of a curve).
const MAX_PRICE: u64 = 1_000_000;
pub const MAX_REGIONS: usize = 8;
/// Declared side depth shares the checked quantity domain, not a small test book.
pub const MAX_DEPTH: u64 = MAX_LOTS as u64;
pub const MAX_TTL_SLOTS: u16 = 150;
mod ladder;
pub use ladder::QuoteLadder;

#[derive(
    AnchorSerialize,
    AnchorDeserialize,
    InitSpace,
    Clone,
    Copy,
    Debug,
    Default,
    PartialEq,
    Eq,
    IdlType,
)]
pub struct PriceRegion {
    pub end_lots: u64,
    pub offset: u64,
    pub slope: u64,
}

#[derive(
    AnchorSerialize, AnchorDeserialize, InitSpace, Clone, Debug, Default, PartialEq, Eq, IdlType,
)]
pub struct LiquidityShape {
    /// 0 disabled, 1 enabled, 3 enabled and maker-inventory reduce-only.
    pub mode: u8,
    pub ttl_slots: u16,
    pub target: i64,
    pub skew_step: u64,
    pub skew_tick: u64,
    pub long_cap: u64,
    pub short_cap: u64,
    pub bid_count: u8,
    pub ask_count: u8,
    pub bids: [PriceRegion; MAX_REGIONS],
    pub asks: [PriceRegion; MAX_REGIONS],
}

impl LiquidityShape {
    pub fn validate(&self) -> QuoteResult<()> {
        self.validate_with_ttl(MAX_TTL_SLOTS)
    }

    pub fn validate_with_ttl(&self, max_slots: u16) -> QuoteResult<()> {
        if !matches!(self.mode, 0 | 1 | 3)
            || !(1..=max_slots).contains(&self.ttl_slots)
            || self.target.unsigned_abs() > MAX_LOTS as u64
            || !(1..=MAX_LOTS as u64).contains(&self.skew_step)
            || self.skew_tick > 1_000
            || self.long_cap > MAX_LOTS as u64
            || self.short_cap > MAX_LOTS as u64
            || (self.bid_count == 0 && self.ask_count == 0)
        {
            return Err(QuoteError::Bounds);
        }
        validate_regions(&self.bids, self.bid_count)?;
        validate_regions(&self.asks, self.ask_count)
    }

    fn side_regions(&self, side: u8) -> QuoteResult<&[PriceRegion]> {
        let (regions, count) = match side {
            0 => (&self.asks, self.ask_count),
            1 => (&self.bids, self.bid_count),
            _ => return Err(QuoteError::Bounds),
        };
        regions.get(..usize::from(count)).ok_or(QuoteError::Bounds)
    }
}

fn validate_regions(regions: &[PriceRegion; MAX_REGIONS], count: u8) -> QuoteResult<()> {
    if usize::from(count) > MAX_REGIONS {
        return Err(QuoteError::Bounds);
    }
    let mut start = 0;
    let mut previous_offset = 0;
    for (index, region) in regions.iter().enumerate() {
        if index >= usize::from(count) {
            if *region != PriceRegion::default() {
                return Err(QuoteError::Bounds);
            }
            continue;
        }
        if region.end_lots <= start
            || region.end_lots > MAX_DEPTH
            || region.offset < previous_offset
            || region.offset > MAX_PRICE
            || region.slope > 1_000
        {
            return Err(QuoteError::Bounds);
        }
        let width = region
            .end_lots
            .checked_sub(start)
            .ok_or(QuoteError::Arithmetic)?;
        previous_offset = region
            .slope
            .checked_mul(width.checked_sub(1).ok_or(QuoteError::Arithmetic)?)
            .and_then(|rising| region.offset.checked_add(rising))
            .ok_or(QuoteError::Arithmetic)?;
        if previous_offset > MAX_PRICE {
            return Err(QuoteError::Bounds);
        }
        start = region.end_lots;
    }
    Ok(())
}
fn add(left: i128, right: i128) -> QuoteResult<i128> {
    left.checked_add(right).ok_or(QuoteError::Arithmetic)
}
fn sub(left: i128, right: i128) -> QuoteResult<i128> {
    left.checked_sub(right).ok_or(QuoteError::Arithmetic)
}
fn mul(left: i128, right: i128) -> QuoteResult<i128> {
    left.checked_mul(right).ok_or(QuoteError::Arithmetic)
}

/// Sum offsets at quantity indices [0, quantity), including jumps at boundaries.
fn offset_prefix(regions: &[PriceRegion], quantity: u64) -> QuoteResult<i128> {
    if quantity > regions.last().map_or(0, |region| region.end_lots) {
        return Err(QuoteError::Capacity);
    }
    let mut start = 0;
    let mut total = 0u64;
    for region in regions {
        if quantity <= start {
            break;
        }
        let width = quantity
            .min(region.end_lots)
            .checked_sub(start)
            .ok_or(QuoteError::Arithmetic)?;
        // Validated width <=1e8 and last offset <=1e6 imply
        // slope*width*(width-1) <= width*1e6 <=1e14. Prefix <=1e14;
        // checked u64 intermediates remain sufficient at the full domain.
        let rising = region
            .slope
            .checked_mul(width)
            .and_then(|value| value.checked_mul(width - 1))
            .ok_or(QuoteError::Arithmetic)?
            / 2;
        total = width
            .checked_mul(region.offset)
            .and_then(|value| value.checked_add(rising))
            .and_then(|value| total.checked_add(value))
            .ok_or(QuoteError::Arithmetic)?;
        start = region.end_lots;
    }
    Ok(i128::from(total))
}

fn potential(shape: &LiquidityShape, inventory: i128) -> QuoteResult<i128> {
    let distance = sub(inventory, i128::from(shape.target))?
        .checked_abs()
        .ok_or(QuoteError::Arithmetic)?;
    // Validated inventory/target are each bounded by MAX_LOTS (1e8), and
    // available() also bounds post-trade inventory. Distance therefore fits u64.
    // Divide that bounded distance at native width; retain wide checked products
    // because the potential itself can exceed u64 at the permitted extremes.
    let distance = u64::try_from(distance).map_err(|_| QuoteError::Arithmetic)?;
    let quotient = distance
        .checked_div(shape.skew_step)
        .ok_or(QuoteError::Arithmetic)?;
    let remainder = distance
        .checked_rem(shape.skew_step)
        .ok_or(QuoteError::Arithmetic)?;
    if quotient == 0 {
        return Ok(0);
    }
    // Before applying tick, sum(floor(j/step)) <= distance*(distance-1)/2
    // <= 19,999,999,900,000,000. Only the final tick product needs i128.
    let triangles = shape
        .skew_step
        .checked_mul(quotient)
        .and_then(|value| value.checked_mul(quotient - 1))
        .ok_or(QuoteError::Arithmetic)?
        / 2;
    let prefix = quotient
        .checked_mul(remainder)
        .and_then(|value| triangles.checked_add(value))
        .ok_or(QuoteError::Arithmetic)?;
    mul(i128::from(shape.skew_tick), i128::from(prefix))
}

/// Exact single-lot change of the convex potential. Endpoint validation needs
/// this increment, not two complete prefix sums and their wide division.
fn potential_marginal(
    shape: &LiquidityShape,
    inventory: i128,
    direction: i128,
) -> QuoteResult<i128> {
    let before = sub(inventory, i128::from(shape.target))?;
    let after = add(before, direction)?;
    let before_distance = before.checked_abs().ok_or(QuoteError::Arithmetic)?;
    let after_distance = after.checked_abs().ok_or(QuoteError::Arithmetic)?;
    let distance = before_distance.max(after_distance);
    let distance = u64::try_from(sub(distance, 1)?).map_err(|_| QuoteError::Arithmetic)?;
    let steps = distance
        .checked_div(shape.skew_step)
        .ok_or(QuoteError::Arithmetic)?;
    let increment = mul(i128::from(shape.skew_tick), i128::from(steps))?;
    if after_distance > before_distance {
        Ok(increment)
    } else {
        sub(0, increment)
    }
}

/// Direct marginal inside its region. Computing two prefixes here would visit
/// every earlier region twice even though those terms cancel exactly.
fn offset_marginal(regions: &[PriceRegion], index: u64) -> QuoteResult<i128> {
    let mut start = 0;
    for region in regions {
        if index < region.end_lots {
            let distance = index.checked_sub(start).ok_or(QuoteError::Arithmetic)?;
            return add(
                i128::from(region.offset),
                mul(i128::from(region.slope), i128::from(distance))?,
            );
        }
        start = region.end_lots;
    }
    Err(QuoteError::Capacity)
}

/// This is only a quantity upper bound; it confers no financial admission.
fn available(shape: &LiquidityShape, side: u8, inventory: i64, consumed: u64) -> QuoteResult<u64> {
    if inventory.unsigned_abs() > MAX_LOTS as u64 || consumed > MAX_DEPTH {
        return Err(QuoteError::Bounds);
    }
    let regions = shape.side_regions(side)?;
    let depth = regions.last().map_or(0, |region| region.end_lots);
    let remaining = if depth > consumed {
        depth - consumed
    } else {
        0
    };
    let mut headroom = if side == 0 {
        add(i128::from(inventory), i128::from(shape.short_cap))?
    } else {
        sub(i128::from(shape.long_cap), i128::from(inventory))?
    };
    if shape.mode == 3 {
        let reducing = if side == 0 {
            i128::from(inventory)
        } else {
            -i128::from(inventory)
        };
        headroom = headroom.min(reducing.max(0));
    }
    u64::try_from(i128::from(remaining).min(headroom).max(0)).map_err(|_| QuoteError::Arithmetic)
}

/// Exact quote arithmetic, used by admitted maker programs and clearing validation.
/// Neither this function nor a direct maker quote authenticates supplied capital state.
pub fn quote_amount(
    shape: &LiquidityShape,
    anchor: u64,
    side: u8,
    lots: u64,
    inventory: i64,
    consumed: u64,
) -> QuoteResult<(u64, u64)> {
    shape.validate()?;
    quote_validated_amount(shape, anchor, side, lots, inventory, consumed)
}

/// Internal only: the public amount API or validate_publication has already
/// validated this exact immutable shape. No account or risk check is skipped.
fn quote_validated_amount(
    shape: &LiquidityShape,
    anchor: u64,
    side: u8,
    lots: u64,
    inventory: i64,
    consumed: u64,
) -> QuoteResult<(u64, u64)> {
    if shape.mode == 0 || !(1..=MAX_PRICE).contains(&anchor) {
        return Err(QuoteError::Bounds);
    }
    let capacity = available(shape, side, inventory, consumed)?;
    if lots == 0 || lots > capacity {
        return Err(QuoteError::Capacity);
    }
    let regions = shape.side_regions(side)?;
    let direction = if side == 0 { -1 } else { 1 };
    let before = i128::from(inventory);
    let after = add(before, mul(direction, i128::from(lots))?)?;
    let end = consumed.checked_add(lots).ok_or(QuoteError::Arithmetic)?;
    let offsets = sub(
        offset_prefix(regions, end)?,
        offset_prefix(regions, consumed)?,
    )?;
    let skew = sub(potential(shape, after)?, potential(shape, before)?)?;
    let gross = sub(
        mul(i128::from(anchor), i128::from(lots))?,
        mul(direction, add(offsets, skew)?)?,
    )?;
    // Region ordering plus a convex potential gives monotone marginals. Validate
    // both endpoints, not just the average, against the global price bounds.
    for index in [0, lots - 1] {
        let current = add(before, mul(direction, i128::from(index))?)?;
        let prefix_index = consumed.checked_add(index).ok_or(QuoteError::Arithmetic)?;
        let spread = offset_marginal(regions, prefix_index)?;
        let change = potential_marginal(shape, current, direction)?;
        let marginal = sub(i128::from(anchor), mul(direction, add(spread, change)?)?)?;
        if !(1..=i128::from(MAX_PRICE)).contains(&marginal) {
            return Err(QuoteError::Bounds);
        }
    }
    Ok((
        u64::try_from(gross).map_err(|_| QuoteError::Arithmetic)?,
        capacity - lots,
    ))
}

/// Immutable pricing input for repeated execution-time comparisons. The caller
/// binds the registration, publication, side and current inventory in clearing.
/// Capacity includes published depth, inventory limits and reduce-only mode.
#[derive(Clone, Copy)]
pub struct ExecutionCurve<'shape> {
    shape: &'shape LiquidityShape,
    anchor: u64,
    side: u8,
    inventory: i64,
    consumed: u64,
    capacity: u64,
}

impl<'shape> ExecutionCurve<'shape> {
    pub fn new(
        shape: &'shape LiquidityShape,
        anchor: u64,
        side: u8,
        inventory: i64,
        consumed: u64,
    ) -> QuoteResult<Self> {
        Self::new_with_ttl(shape, anchor, side, inventory, consumed, MAX_TTL_SLOTS)
    }

    pub fn new_with_ttl(
        shape: &'shape LiquidityShape, anchor: u64, side: u8,
        inventory: i64, consumed: u64, max_slots: u16,
    ) -> QuoteResult<Self> {
        shape.validate_with_ttl(max_slots)?;
        if side > 1 || !(1..=MAX_PRICE).contains(&anchor) {
            return Err(QuoteError::Bounds);
        }
        let published = available(shape, side, inventory, consumed)?;
        Ok(Self {
            shape,
            anchor,
            side,
            inventory,
            consumed,
            capacity: if shape.mode == 0 { 0 } else { published },
        })
    }

    pub(crate) fn side(self) -> u8 {
        self.side
    }

    pub(crate) fn capacity(self) -> u64 {
        self.capacity
    }

    pub fn quote(self, lots: u64) -> QuoteResult<(u64, u64)> {
        if lots == 0 || lots > self.capacity {
            return Err(QuoteError::Capacity);
        }
        quote_validated_amount(self.shape, self.anchor, self.side, lots, self.inventory, self.consumed)
    }

    pub(crate) fn gross(self, lots: u64) -> QuoteResult<u64> {
        quote_validated_amount(
            self.shape,
            self.anchor,
            self.side,
            lots,
            self.inventory,
            self.consumed,
        )
        .map(|(gross, _)| gross)
    }
}
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn native_width_division_preserves_wide_potential_and_target_turn() {
        let mut shape = LiquidityShape {
            target: -100_000_000,
            skew_step: 1,
            skew_tick: 1000,
            ..Default::default()
        };
        // 1000 * sum(0..200_000_000); deliberately larger than u64::MAX.
        assert_eq!(
            potential(&shape, 100_000_000).unwrap(),
            19_999_999_900_000_000_000
        );
        shape.target = 0;
        shape.skew_step = 2;
        shape.skew_tick = 2;
        for (distance, expected) in [0, 0, 0, 2, 4, 8, 12].into_iter().enumerate() {
            assert_eq!(potential(&shape, distance as i128).unwrap(), expected);
            assert_eq!(potential(&shape, -(distance as i128)).unwrap(), expected);
        }
        shape.skew_step = 0;
        assert_eq!(potential(&shape, 1), Err(QuoteError::Arithmetic));
    }

}
