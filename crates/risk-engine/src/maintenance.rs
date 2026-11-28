//! Maintenance health for a complete, market-ordered set of occupied slots.
use crate::{
    margin_atoms,
    withdrawal::{MarketWindow, OccupiedSlot},
    MM_BPS,
};
use clearing_accounting::{add, cash_add, scaled, sub, Error, Result, MAX_CASH};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MaintenanceHealth {
    pub equity: i128,
    pub deficit: i128,
}

pub fn maintenance_health(
    cash: u64,
    slots: &[OccupiedSlot],
    windows: &[MarketWindow],
) -> Result<MaintenanceHealth> {
    if cash > MAX_CASH
        || slots
            .windows(2)
            .any(|pair| pair[0].market >= pair[1].market)
    {
        return Err(Error::Invariant);
    }
    let mut equity = scaled(cash)?;
    let mut maintenance = 0;
    let mut windows = windows.iter();
    for slot in slots {
        let position = slot.position;
        position.validate()?;
        let claim = if position.lots == 0 {
            position.virtual_scaled
        } else {
            let window = windows
                .next()
                .filter(|window| window.market == slot.market)
                .ok_or(Error::Invariant)?;
            let risk = window.current;
            maintenance = cash_add(
                maintenance,
                margin_atoms(position.lots, risk.upper, MM_BPS)?,
            )?;
            position.unpaid(risk.adverse_price(position.lots)?, risk.funding)?
        };
        equity = add(equity, claim.min(0))?;
    }
    if windows.next().is_some() {
        return Err(Error::Invariant);
    }
    Ok(MaintenanceHealth {
        equity,
        deficit: sub(scaled(maintenance)?, equity)?.max(0),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Risk;
    use clearing_accounting::{Position, SCALE};

    #[test]
    fn counts_flat_debt_funding_and_each_markets_rounded_margin_once() {
        let position = |market, lots, value| OccupiedSlot {
            market,
            position: Position {
                lots,
                virtual_scaled: value * SCALE,
                generation: 1,
                ..Default::default()
            },
        };
        let slots = [
            position(0, 1, -100),
            position(1, 0, -3),
            position(12, -1, 100),
            position(20, 1, -90),
        ];
        let window = |market, funding| MarketWindow {
            market,
            current: Risk {
                lower: 99,
                upper: 101,
                funding,
            },
            funding_low: funding,
            funding_high: funding,
        };
        let windows = [window(0, SCALE), window(12, 0), window(20, 0)];
        // Current claims are -2, -3, -1 and +9. Equity is 16 - 6. Each open
        // lot needs ceil(101 * 5%) = 6 atoms, so the maintenance deficit is 8.
        assert_eq!(
            maintenance_health(16, &slots, &windows).unwrap(),
            MaintenanceHealth {
                equity: 10 * SCALE,
                deficit: 8 * SCALE
            }
        );
        assert!(maintenance_health(16, &slots, &windows[1..]).is_err());
        assert!(maintenance_health(16, &slots, &[windows[0], windows[2], windows[1]]).is_err());
    }
}
