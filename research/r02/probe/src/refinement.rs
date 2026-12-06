//! Research opcode 17 signs a seed menu and a bounded, one-round transfer rule.
use super::*;
use pinocchio::cpi::get_return_data;

pub fn run(id: &Pubkey, accounts: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    // Delegate all account, quote, seed vector and authorization checks to the
    // same finite-menu evaluator. Both rounds observe one atomic read snapshot.
    require(ix.len() >= 86 && ix[1] == 2, 80)?;
    let (n, k, p, count, budget) = (
        ix[2] as usize,
        ix[3] as usize,
        ix[7] as usize,
        ix[8] as usize,
        ix[9] as usize,
    );
    require(budget <= 32 && count <= budget, 81)?;
    super::routing::run(id, accounts, ix)?;
    let ret = get_return_data().ok_or(ProgramError::Custom(86))?;
    require(
        ret.program_id() == id && ret.as_slice().len() == (9 + n) * 8,
        86,
    )?;
    let seed: Vec<u8> = (0..n)
        .map(|j| num(ret.as_slice(), 8 * (9 + j)) as u8)
        .collect();
    let mut expanded = ix.to_vec();
    let start = 86 + n;
    let mut masks = vec![0u64; n];
    for v in ix[start..].chunks_exact(n) {
        for (j, &z) in v.iter().enumerate() {
            if z > 0 {
                masks[j] |= 1u64 << z;
            }
        }
    }
    // Canonical source/destination ordinals. Move either one lot or the source's
    // entire contribution. Ineligible, repeated and over-quota proposals do not
    // enter the authorized derived menu. The signed budget bounds its cardinality.
    for (from, &lots) in seed.iter().enumerate().filter(|(_, z)| **z != 0) {
        for to in 0..n {
            if from == to {
                continue;
            }
            for step in [1, lots] {
                if usize::from(expanded[8]) == budget {
                    break;
                }
                let mut v = seed.clone();
                v[from] -= step;
                v[to] += step;
                if v.iter().filter(|z| **z != 0).count() > k
                    || expanded[start..]
                        .chunks_exact(n)
                        .any(|old| old == v.as_slice())
                    || v.iter()
                        .enumerate()
                        .any(|(j, &z)| z != 0 && (masks[j] | (1u64 << z)).count_ones() as usize > p)
                {
                    continue;
                }
                for (j, &z) in v.iter().enumerate() {
                    if z > 0 {
                        masks[j] |= 1u64 << z;
                    }
                }
                expanded.extend_from_slice(&v);
                expanded[8] += 1;
            }
        }
    }
    if expanded[8] == ix[8] {
        return Ok(());
    }
    super::routing::run(id, accounts, &expanded)
}
