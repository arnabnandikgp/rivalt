use super::*;
pub const MAX_POINTS: usize = 32;
pub const MAX_LOTS: u64 = 100_000_000;
pub const PUBLICATION: usize = 161;
pub const PREFIX: usize = 324;
pub const HEADER: usize = 60;
pub const POINT: usize = 24;
pub const REG: usize = 208;
pub const LANE: usize = 144;

pub fn sizes(input: &[u8], count: usize, total: u64) -> ProgramResult {
    require(
        (1..=MAX_POINTS).contains(&count) && input.len() == count * 8,
        10,
    )?;
    let mut prior = 0;
    for word in input.chunks_exact(8) {
        let n = num(word, 0);
        require(n > prior && n <= total && n <= MAX_LOTS, 11)?;
        prior = n;
    }
    Ok(())
}

// Called immediately after CPI, after checking the runtime-provided producer identity.
pub fn validate(req: &[u8], response: &[u8], valid_through: u64) -> ProgramResult {
    require(req.len() >= PREFIX, 12)?;
    validate_bound(req, response, valid_through, &hash(req).to_bytes())
}

pub fn validate_bound(
    req: &[u8],
    response: &[u8],
    valid_through: u64,
    digest: &[u8; 32],
) -> ProgramResult {
    require(
        req.len() >= PREFIX && req[0] == 1 && req[2] <= 1 && req[3] == 0,
        12,
    )?;
    let count = usize::from(req[1]);
    sizes(&req[PREFIX..], count, num(req, 308))?;
    require(response.len() == HEADER + POINT * count, 13)?;
    require(
        response[..4] == [1, 0, req[1], 0]
            && response[4..36] == *digest
            && num(response, 36) == num(req, 252)
            && num(response, 44) == num(req, 260)
            && num(response, 52) == valid_through
            && valid_through >= num(req, 268),
        14,
    )?;
    for (i, p) in response[HEADER..].chunks_exact(POINT).enumerate() {
        let n = num(p, 0);
        let gross = num(p, 8);
        require(n == num(req, PREFIX + 8 * i) && p[17..] == [0; 7], 15)?;
        // Price quantum is one millionth of an atom and the maximum is one billion atoms/lot.
        require(
            match p[16] {
                0 => gross >= n.div_ceil(1_000_000) && gross <= n * 1_000_000_000,
                1 => gross == 0,
                _ => false,
            },
            16,
        )?;
    }
    Ok(())
}
