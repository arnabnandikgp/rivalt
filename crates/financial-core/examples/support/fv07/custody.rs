use super::{mark, u};
use rivalt_v03_core::{settlement, withdrawal, Error, Position, Result, MAX_CASH};

pub fn run(row: &[i128]) -> Result<Vec<i128>> {
    match *row {
        [0, cash, active, fees, pools, vault, amount, w] => {
            // Mirror the two surrounding CashLedger checks in clearing, widened.
            if active + fees + pools > vault.min(MAX_CASH) {
                return Err(Error::Bounds);
            }
            let (c, a, v) =
                settlement::external_cash(u(cash)?, u(active)?, u(vault)?, u(amount)?, w == 1)?;
            if i128::from(a) + fees + pools > MAX_CASH {
                return Err(Error::Bounds);
            }
            Ok(vec![c.into(), a.into(), v.into()])
        }
        [1, x, carry] => {
            let (ins, protocol, next) = settlement::classify_fee(x, carry.try_into().unwrap())?;
            Ok(vec![ins, protocol, next.into()])
        }
        [2, c, r, x, a, b] => {
            let leg = |mid, debt: i128| {
                (
                    mid,
                    Position {
                        trading: -debt,
                        ..Position::default()
                    },
                    mark(100, 0),
                )
            };
            let p = withdrawal::plan(c, r, x, &[leg(1, a), leg(2, b)])?;
            let (l, h) = (&p.collections[0], &p.collections[1]);
            assert_eq!((l.market, h.market), (1, 2));
            assert_eq!(
                (l.position, h.position),
                (Position::default(), Position::default())
            );
            assert_eq!(p.available_cash + l.atoms + h.atoms, c);
            Ok(vec![
                p.available_cash,
                l.atoms,
                h.atoms,
                l.pool_subatoms,
                h.pool_subatoms,
                l.dust_subatoms,
                h.dust_subatoms,
            ])
        }
        [3, s, v, p, n] => {
            let out = settlement::external_recovery(s, v, p, n)?;
            let j = out.journal;
            Ok(vec![
                out.source,
                out.vault,
                out.pool,
                j.claims,
                j.resources,
                j.adjustment,
            ])
        }
        _ => panic!("bad custody row"),
    }
}
