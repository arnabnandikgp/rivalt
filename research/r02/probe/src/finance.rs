//! Read-only metering entrypoint for a synthetic financial snapshot and two actual maker publications.
use super::*;
use pinocchio::cpi::{get_return_data, set_return_data};

pub fn run(id: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> ProgramResult {
    // stage 0 = quotes, 1 = financial only, 2 = combined cached, 3 = combined full.
    require(
        data.len() == 5 + 108 + 64 && data[1] <= 4 && data[2] <= 3,
        71,
    )?;
    let stage = data[1];
    let family = data[2];
    let cross = data[3] as usize;
    let seed = data[4];
    let request = &data[5..113];
    let op = match family {
        0 | 1 => 11,
        2 => 2,
        _ => 3,
    };
    require(
        request[0] == op
            && request[1] == 4
            && request[2] <= 1
            && request[3] == 0
            && num(request, 36) == 4,
        71,
    )?;
    for i in 0..4 {
        require(num(request, 76 + i * 8) == 1 + i as u64, 71)?;
    }
    let mut prices = [[0; 4]; 2];
    if stage == 1 || stage == 4 {
        // Local prequoted control. The combined path never trusts these external price words.
        let [trader] = accounts else {
            return Err(ProgramError::NotEnoughAccountKeys);
        };
        require(trader.is_signer(), 71)?;
        for (i, price) in prices.iter_mut().flatten().enumerate() {
            *price = num(data, 113 + i * 8);
        }
    } else {
        let width = if family < 2 { 3 } else { 6 };
        require(
            accounts.len() == 2 * width
                && accounts[0].key() == accounts[width].key()
                && accounts[1].key() != accounts[width + 1].key()
                && data[113..].iter().all(|b| *b == 0),
            71,
        )?;
        for (i, a) in accounts.chunks_exact(width).enumerate() {
            // Bench economics use +2 inventory and 2/1 consumed lots in both synthetic lanes.
            {
                let l = a[1].try_borrow_data()?;
                require(
                    l.len() == LANE && num(&l, 72) == 2 && num(&l, 80) == 2 && num(&l, 88) == 1,
                    71,
                )?;
            }
            if family < 2 {
                {
                    let p = a[2].try_borrow_data()?;
                    require(p.get(176) == Some(&family), 71)?;
                }
                super::surface::observe(id, a, request)?;
            } else {
                super::gateway::query(id, a, request)?;
            }
            let ret = get_return_data().ok_or(ProgramError::Custom(72))?;
            let b = ret.as_slice();
            require(ret.program_id() == id && b.len() == 104, 72)?;
            for (j, g) in prices[i].iter_mut().enumerate() {
                let at = 8 + 24 * j;
                require(num(b, at) == j as u64 + 1 && b[at + 16] <= 1, 72)?;
                *g = num(b, at + 8);
                require((*g == 0) == (b[at + 16] == 1), 72)?;
            }
        }
    }
    let mut out = Vec::with_capacity(144);
    for g in prices.iter().flatten() {
        out.extend_from_slice(&g.to_le_bytes());
    }
    if stage != 0 {
        let res = r02_admission::benchmark::run_fixture(
            prices,
            request[2] == 0,
            cross,
            seed,
            num(request, 60),
            num(request, 68),
            stage == 3,
            stage == 4,
        )
        .map_err(|_| ProgramError::Custom(73))?;
        for v in [
            res.first_lots,
            res.gross,
            res.fee,
            res.net,
            u64::from(res.feasible),
            u64::from(res.pruned),
            u64::from(res.counts.trader_evaluations),
            u64::from(res.counts.trader_hits),
            u64::from(res.counts.maker_evaluations),
            u64::from(res.counts.maker_hits),
            u64::from(res.counts.materializations),
        ] {
            out.extend_from_slice(&v.to_le_bytes());
        }
    }
    set_return_data(&out);
    Ok(())
}
