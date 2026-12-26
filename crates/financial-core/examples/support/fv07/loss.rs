use super::{mark, u};
use rivalt_v03_core::{
    adl::full_pair,
    default::{MarketPolicy, SettlementStatus},
    resolution::{CaseId, DrawBudget, InsuranceBalances, InsuranceReservation, WrittenOffDebt},
    takeover::{self, Receiver},
    Position, Result, SCALE,
};

fn leg(q: i128) -> Position {
    Position {
        q,
        basis: q * 100 * SCALE,
        ..Default::default()
    }
}

pub fn run(row: &[i128]) -> Result<Vec<i128>> {
    match *row {
        [0, q, b, p, i, c, z] => {
            let other = Position {
                trading: z * SCALE,
                ..leg(b)
            };
            let a = full_pair(mark(p, i * SCALE), leg(q), c, other, 7 * SCALE)?;
            let r = a.opposite_after;
            assert_eq!((r.q, r.basis, r.checkpoint), (0, 0, 0));
            Ok(vec![
                a.closed_lots,
                a.aggregate_notional,
                a.sacrificed_profit,
                r.trading + r.funding,
                a.collected_units,
                a.pool_after,
                a.journal.claims,
                a.journal.resources,
                a.journal.adjustment,
            ])
        }
        [1, q, p, c, k, b] => {
            let receiver = Receiver {
                position: Position::default(),
                committed_cash: k,
                reserved_cash: 1,
                max_base: 3,
                reserved_base: b,
                stress_atoms: 1,
            };
            let v = takeover::value(1, mark(p, 0), leg(q), c, 0, receiver)?;
            let a = v.trader_closed();
            let r = v.receiver_after;
            assert_eq!(v.transferred, r.q);
            for x in [
                r.basis,
                a.basis,
                a.trading,
                v.equity,
                v.maintenance_surplus_bps,
            ] {
                assert_eq!(x % SCALE, 0);
            }
            Ok(vec![
                r.q,
                r.basis / SCALE,
                a.q,
                a.basis / SCALE,
                a.trading / SCALE,
                v.equity / SCALE,
                v.maintenance_surplus_bps / SCALE,
            ])
        }
        [2, f, b, r, k, e, m] => {
            let policy = MarketPolicy {
                market: 1,
                status: SettlementStatus::Normal,
                epoch: 0,
                revision: 1,
            };
            let flat = Position {
                trading: -f,
                ..Default::default()
            };
            let evidence = policy.observe_isolated(0, flat, mark(100, 0))?;
            let id = CaseId {
                market: 1,
                custody_shard: 0,
                epoch: 1,
                obligation: [1; 32],
                generation: 1,
            };
            let (debt, cleared, write) = WrittenOffDebt::from_flat_position(id, evidence, flat, 0)?;
            assert_eq!(cleared, Position::default());
            let balances = InsuranceBalances {
                market: 1,
                custody_shard: 0,
                budget: DrawBudget {
                    funding_epoch: 3,
                    limit_atoms: 3,
                    drawn_atoms: 1,
                },
                insurance_tokens: k + 2,
                insurance_funded: k,
                custody_tokens: 2,
                available_units: SCALE,
                refund_units: r,
            };
            let receipt = CaseId {
                generation: if m == 1 { 1 } else { 2 },
                ..id
            };
            let (held, after, draw) = InsuranceReservation::draw(receipt, balances, b, u(e)?)?;
            let units = held.held_units();
            let (settled, out, refund) = held.settle(debt, after)?;
            Ok(vec![
                write.claims,
                write.resources,
                write.adjustment,
                units,
                draw.claims,
                draw.resources,
                draw.adjustment,
                refund.claims,
                refund.resources,
                refund.adjustment,
                settled.uncovered_units(),
                out.budget.funding_epoch.into(),
                out.budget.drawn_atoms,
                out.insurance_tokens,
                out.insurance_funded,
                out.custody_tokens,
                out.available_units,
                out.refund_units,
            ])
        }
        _ => panic!("unknown loss case"),
    }
}
