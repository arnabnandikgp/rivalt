//! Test adapter. Each input row is one transition on a canonical prior state.
use rivalt_v03_core::settlement::collect_flat_fraction;
use rivalt_v03_core::{
    risk::{portfolio, Contribution, Snapshot},
    settlement::{collect, fund},
    Error, Position, Result,
};
use std::io::{self, BufRead};

fn evaluate(op: &str, a: &[i128]) -> Result<Vec<i128>> {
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
        "pay" => {
            let x = fund(p, price, index, cash, pool, delta, minimum, false)?;
            (x.position, x.cash, x.pool)
        }
        "checkpoint" => (p.realize_funding(index)?, cash, pool),
        "read" => (p, cash, pool),
        _ => return Err(Error::Bounds),
    };
    let m = Snapshot {
        price,
        index,
        maintenance_bps: 500,
        initial_bps: 1000,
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
