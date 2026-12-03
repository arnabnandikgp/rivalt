//! Test adapter. Each input row is one transition on a canonical prior state.
use rivalt_v03_core::settlement::collect_flat_fraction;
use rivalt_v03_core::{
    risk::{portfolio, Contribution, Snapshot},
    settlement::{collect, fund},
    Error, Position, Result,
};
use std::io::{self, BufRead};

fn routed_admission(a: &[i128]) -> Result<Vec<i128>> {
    use rivalt_v03_core::routing::{plan_route, Candidate, Execution, Limits, Participant, Quote};
    let &[mark, unit_atoms, delta, trader_cash, maker_cash, stress] = a else {
        return Err(Error::Bounds);
    };
    let quantity =
        u64::try_from(delta.checked_abs().ok_or(Error::Bounds)?).map_err(|_| Error::Bounds)?;
    let gross_atoms = quantity
        .checked_mul(u64::try_from(unit_atoms).map_err(|_| Error::Bounds)?)
        .ok_or(Error::Bounds)?;
    let candidate = Candidate {
        id: 1,
        authority_epoch: 1,
        control_epoch: 1,
        shape_epoch: 1,
        depth_epoch: 1,
    };
    let limits = Limits {
        candidates: [candidate],
        buy: delta > 0,
        quantity,
        all_in: if delta > 0 { u64::MAX } else { 0 },
        max_fee: u64::MAX,
        execution: Execution::Explicit([quantity]),
    };
    let quote = Quote {
        candidate,
        live: true,
        lots: quantity,
        gross_atoms,
    };
    let leg = [(
        0,
        Position::default(),
        Snapshot {
            price: mark,
            index: 0,
            initial_bps: 1000,
            maintenance_bps: 500,
        },
    )];
    let participant = |id, cash| -> Result<Participant<'_>> {
        Ok(Participant {
            id: [id; 32],
            cash: u64::try_from(cash).map_err(|_| Error::Bounds)?,
            funded_fraction: 0,
            reserved: 0,
            extra_risk_reservation: 0,
            restricted_markets: &[],
            base_limit: 100_000_000,
            legs: &leg,
        })
    };
    let fills = plan_route(
        0,
        u16::try_from(stress).map_err(|_| Error::Bounds)?,
        &limits,
        [quote],
        participant(0, trader_cash)?,
        [participant(1, maker_cash)?],
    )?;
    let maker = fills.makers[0].ok_or(Error::Bounds)?;
    Ok(vec![
        i128::from(fills.totals.fee_atoms),
        fills.trader.position.q,
        maker.position.q,
        i128::from(fills.trader.cash),
        i128::from(maker.cash),
        maker.after.eligible,
        maker.after.surplus_bps,
    ])
}

fn resolution_case(op: &str, a: &[i128]) -> Result<Vec<i128>> {
    use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
    use rivalt_v03_core::resolution::{
        CaseId, DrawBudget, InsuranceBalances, InsuranceReservation, WrittenOffDebt,
    };
    let &[face, bound, cap, tokens, funded, vault, available, carry, gross_before, epoch] = a
    else {
        return Err(Error::Bounds);
    };
    let position = Position {
        trading: face.checked_neg().ok_or(Error::Arithmetic)?,
        ..Position::default()
    };
    let market = Snapshot {
        price: rivalt_v03_core::SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    };
    let evidence = MarketPolicy {
        market: 1,
        epoch: 0,
        revision: 1,
        status: SettlementStatus::Normal,
    }
    .observe_isolated(0, position, market)?;
    let id = CaseId {
        market: 1,
        custody_shard: 0,
        epoch: evidence.policy.epoch,
        obligation: [2; 32],
        generation: 1,
    };
    let (debt, _, write_off) = WrittenOffDebt::from_flat_position(id, evidence, position, 0)?;
    if op == "impair-case" {
        let (closed, remaining, loss) = debt.impair(
            1,
            1,
            Position {
                trading: bound,
                ..Position::default()
            },
            face,
        )?;
        return Ok(vec![
            closed.uncovered_units(),
            remaining.trading,
            write_off.claims,
            write_off.adjustment,
            loss.claims,
            loss.adjustment,
        ]);
    }
    let before = InsuranceBalances {
        market: 1,
        custody_shard: 0,
        budget: DrawBudget {
            funding_epoch: 0,
            limit_atoms: cap,
            drawn_atoms: gross_before,
        },
        insurance_tokens: tokens,
        insurance_funded: funded,
        custody_tokens: vault,
        available_units: available,
        refund_units: carry,
    };
    let (reserve, drawn, draw) = InsuranceReservation::draw(
        id,
        before,
        bound,
        u64::try_from(epoch).map_err(|_| Error::Bounds)?,
    )?;
    let held = reserve.held_units();
    let (closed, after, refund) = reserve.settle(debt, drawn)?;
    Ok(vec![
        drawn.insurance_tokens,
        drawn.insurance_funded,
        drawn.custody_tokens,
        held,
        draw.claims,
        draw.resources,
        draw.adjustment,
        write_off.claims,
        write_off.resources,
        write_off.adjustment,
        after.insurance_tokens,
        after.insurance_funded,
        after.custody_tokens,
        after.available_units,
        after.refund_units,
        refund.claims,
        refund.resources,
        refund.adjustment,
        closed.uncovered_units(),
        after.budget.drawn_atoms,
    ])
}

fn takeover_case(a: &[i128]) -> Result<Vec<i128>> {
    use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
    use rivalt_v03_core::takeover::{value_funded, Receiver};
    let (a, fractions) = a.split_at_checked(16).ok_or(Error::Bounds)?;
    let (lane, back) = match fractions {
        [] => (0, 0),
        &[lane, back] => (lane, back),
        _ => return Err(Error::Bounds),
    };
    let &[q, entry, cash, trade, funding, mark, index, back_q, back_entry, back_cash, cap, reserved_base, stress, carry, pool, restricted] =
        a
    else {
        return Err(Error::Bounds);
    };
    if !matches!(restricted, 0 | 1) {
        return Err(Error::Bounds);
    }
    let position = |q: i128, entry: i128| -> Result<Position> {
        Ok(Position {
            q,
            basis: q.checked_mul(entry).ok_or(Error::Arithmetic)?,
            ..Position::default()
        })
    };
    let trader = Position {
        trading: trade,
        funding,
        ..position(q, entry)?
    };
    let receiver = Receiver {
        position: position(back_q, back_entry)?,
        committed_cash: back_cash,
        reserved_cash: 0,
        max_base: cap,
        reserved_base,
        stress_atoms: stress,
    };
    let snapshot = Snapshot {
        price: mark,
        index,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let v = value_funded(
        1,
        snapshot,
        trader,
        rivalt_v03_core::risk::funded_units(cash, lane)?,
        0,
        receiver,
        back,
    )?;
    let policy = MarketPolicy {
        market: 1,
        epoch: 1,
        revision: 2,
        status: if restricted == 1 {
            SettlementStatus::Pending
        } else {
            SettlementStatus::Normal
        },
    };
    let allocation = v.allocate(policy, pool, carry)?;
    let r = allocation.trader_residual;
    let b = v.receiver_after;
    Ok(vec![
        v.transferred,
        v.equity,
        v.maintenance_surplus_bps,
        v.trader_closed().trading,
        v.trader_closed().funding,
        b.q,
        b.basis,
        b.checkpoint,
        b.trading,
        b.funding,
        r.credit_atoms,
        r.retained_units,
        allocation.trader_flat.trading,
        allocation.trader_flat.funding,
        allocation.required_insurance_units,
        allocation.pool_units,
        i128::from(allocation.frozen_claim_epoch.is_some()),
    ])
}

fn evaluate(op: &str, a: &[i128]) -> Result<Vec<i128>> {
    if op == "adl-full" {
        let &[q, b, j, t, f, r, rb, rj, rt, rf, cash, pool, price, index] = a else {
            return Err(Error::Bounds);
        };
        let snapshot = Snapshot {
            price,
            index,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let left = Position {
            q,
            basis: b,
            checkpoint: j,
            trading: t,
            funding: f,
        };
        let right = Position {
            q: r,
            basis: rb,
            checkpoint: rj,
            trading: rt,
            funding: rf,
        };
        let plan = rivalt_v03_core::adl::full_pair(snapshot, left, cash, right, pool)?;
        return Ok(vec![
            plan.closed_lots,
            plan.aggregate_notional,
            plan.sacrificed_profit,
            plan.opposite_after.trading,
            plan.opposite_after.funding,
            plan.pool_after,
            plan.journal.claims,
            plan.journal.resources,
            plan.journal.adjustment,
        ]);
    }
    if op == "receipt-reserves" {
        use rivalt_v03_core::{cohort::FundedCohort, receipt::Receipt};
        let &[q, w, lower, upper, price, index, cash, pool, insurance, count] = a else {
            return Err(Error::Bounds);
        };
        let cell = FundedCohort {
            members: u32::try_from(count).map_err(|_| Error::Bounds)?,
            generation: 1,
            q,
            w,
            cash: u128::try_from(cash).map_err(|_| Error::Bounds)?,
        };
        let snapshot = Snapshot {
            price,
            index,
            initial_bps: 1000,
            maintenance_bps: 500,
        };
        let (receipt, _) = Receipt::commit(cell, lower, upper, snapshot, pool, insurance)?;
        let b = receipt.bounds();
        let r = receipt.reserves();
        return Ok(vec![
            b.equity,
            b.claims,
            b.deficit,
            r.draw_atoms,
            r.claim_units,
            r.refund_units,
            r.available_units,
        ]);
    }
    if op == "takeover" {
        return takeover_case(a);
    }
    if matches!(op, "insurance-case" | "impair-case") {
        return resolution_case(op, a);
    }
    if op == "policy-health" {
        use rivalt_v03_core::default::{portfolio_policy, MarketPolicy, SettlementStatus};
        let (&cash, rest) = a.split_first().ok_or(Error::Bounds)?;
        let (&reserved, rows) = rest.split_first().ok_or(Error::Bounds)?;
        if rows.len() % 10 != 0 {
            return Err(Error::Bounds);
        }
        let mut legs = Vec::new();
        let mut policies = Vec::new();
        for (id, row) in rows.chunks_exact(10).enumerate() {
            let &[q, basis, checkpoint, trading, funding, price, index, maintenance_bps, initial_bps, pending] =
                row
            else {
                return Err(Error::Bounds);
            };
            let status = match pending {
                0 => SettlementStatus::Normal,
                1 => SettlementStatus::Pending,
                _ => return Err(Error::Bounds),
            };
            legs.push((
                id as u32,
                Position {
                    q,
                    basis,
                    checkpoint,
                    trading,
                    funding,
                },
                Snapshot {
                    price,
                    index,
                    maintenance_bps,
                    initial_bps,
                },
            ));
            policies.push(MarketPolicy {
                market: id as u32,
                status,
                epoch: pending as u64,
                revision: 1 + pending as u64,
            });
        }
        let h = portfolio_policy(cash, reserved, &legs, &policies)?;
        return Ok(vec![
            h.normal.equity,
            h.normal.surplus_bps,
            h.normal.eligible,
            h.normal.initial_atoms,
            h.conservative_equity,
            h.conservative_surplus_bps,
            i128::from(h.restricted),
        ]);
    }
    if op == "route-admit" {
        return routed_admission(a);
    }
    let &[q, basis, checkpoint, trading, funding, cash, pool, price, index, delta, execution, minimum, tail, dust] =
        a
    else {
        return Err(Error::Bounds);
    };
    let p = Position {
        q,
        basis,
        checkpoint,
        trading,
        funding,
    };
    let m = Snapshot {
        price,
        index,
        maintenance_bps: 500,
        initial_bps: 1000,
    };
    let mut tail = tail;
    let mut dust = dust;
    let (p, cash, pool) = match op {
        "fill" => (p.fill(delta, execution, index)?, cash, pool),
        "gross" => (p.fill_notional(delta, execution, index)?, cash, pool),
        "collect" => {
            let x = collect(p, price, index, cash, 0, pool)?;
            let debt = -(x.position.trading + x.position.funding);
            if x.position.q == 0 && (1..rivalt_v03_core::SCALE).contains(&debt) && x.cash > 0 {
                let plan = collect_flat_fraction(&[x.position], 0, x.cash, 0)?;
                tail += plan.pool_credit_subatoms;
                dust += plan.dust_credit_subatoms;
                let whole = tail / rivalt_v03_core::SCALE;
                tail %= rivalt_v03_core::SCALE;
                (plan.position, plan.cash, x.pool + whole)
            } else {
                (x.position, x.cash, x.pool)
            }
        }
        "withdraw" => {
            let plan = rivalt_v03_core::withdrawal::plan(cash, 0, delta, &[(0, p, m)])?;
            let row = &plan.collections[0];
            tail += row.pool_subatoms;
            dust += row.dust_subatoms;
            let whole = tail / rivalt_v03_core::SCALE;
            tail %= rivalt_v03_core::SCALE;
            (row.position, plan.available_cash - delta, pool + whole)
        }
        "pay" => {
            let x = fund(p, price, index, cash, pool, delta, minimum, false)?;
            (x.position, x.cash, x.pool)
        }
        "checkpoint" => (p.realize_funding(index)?, cash, pool),
        "read" => (p, cash, pool),
        _ => return Err(Error::Bounds),
    };
    let h = portfolio(cash, 0, &[(0, p, m)])?;
    let c = Contribution::isolated(p, cash)?;
    Ok(vec![
        p.q,
        p.basis,
        p.checkpoint,
        p.trading,
        p.funding,
        cash,
        pool,
        h.equity,
        h.surplus_bps,
        h.eligible,
        h.initial_atoms,
        c.w,
        tail,
        dust,
    ])
}

fn main() {
    for row in io::stdin().lock().lines() {
        let row = row.unwrap();
        let mut fields = row.split_whitespace();
        let op = fields.next().unwrap();
        let a: Vec<i128> = fields.map(|s| s.parse().unwrap()).collect();
        match evaluate(op, &a) {
            Ok(values) => println!(
                "{}",
                values
                    .iter()
                    .map(ToString::to_string)
                    .collect::<Vec<_>>()
                    .join(" ")
            ),
            Err(err) => println!("reject {err:?}"),
        }
    }
}
