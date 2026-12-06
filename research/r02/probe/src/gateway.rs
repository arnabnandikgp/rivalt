use super::*;
use pinocchio::{
    cpi::{get_return_data, invoke, set_return_data},
    instruction::{AccountMeta, Instruction},
    sysvars::{clock::Clock, Sysvar},
};

// Public local governance identity; changing governance is outside this prototype.
const GOV: Pubkey = [
    15, 140, 92, 196, 188, 162, 107, 125, 51, 190, 198, 85, 172, 243, 61, 149, 212, 35, 39, 189,
    234, 45, 15, 19, 223, 116, 222, 74, 143, 138, 72, 13,
];
const LOADER: Pubkey = [
    2, 168, 246, 145, 78, 136, 161, 176, 226, 16, 21, 62, 247, 99, 174, 43, 0, 194, 185, 61, 22,
    193, 36, 210, 192, 83, 122, 16, 4, 128, 0, 0,
];

fn code(prog: &AccountInfo, data: &AccountInfo) -> Result<[u8; 32], ProgramError> {
    require(
        prog.executable()
            && !data.executable()
            && prog.owner() == &LOADER
            && data.owner() == &LOADER,
        20,
    )?;
    let h = prog.try_borrow_data()?;
    let b = data.try_borrow_data()?;
    require(
        h.len() == 36
            && h[..4] == [2, 0, 0, 0]
            && &h[4..] == data.key()
            && b.len() > 45
            && b.len() <= 1_048_576
            && b[..4] == [3, 0, 0, 0],
        21,
    )?;
    Ok(hash(&b).to_bytes()) // Includes deployment slot and upgrade authority.
}
#[cfg_attr(feature = "routing", inline(never))]
pub fn process(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    match ix.first() {
        Some(0) => {
            let [gov, owner, lane] = a else {
                return Err(ProgramError::NotEnoughAccountKeys);
            };
            require(
                ix.len() == 57
                    && gov.key() == &GOV
                    && gov.is_signer()
                    && owner.is_signer()
                    && lane.is_signer()
                    && lane.is_owned_by(id)
                    && lane.is_writable(),
                22,
            )?;
            let mut b = lane.try_borrow_mut_data()?;
            require(
                b.len() == LANE
                    && b.iter().all(|&x| x == 0)
                    && (num(ix, 33) as i64).unsigned_abs() <= MAX_LOTS
                    && num(ix, 41) <= MAX_LOTS
                    && num(ix, 49) <= MAX_LOTS,
                23,
            )?;
            b[..8].copy_from_slice(b"R02LANE1");
            key(&mut b, 8, owner.key());
            key(&mut b, 40, &ix[1..33]);
            b[72..96].copy_from_slice(&ix[33..57]);
            put(&mut b, 96, 1);
            put(&mut b, 104, 1);
            Ok(())
        }
        Some(1) => approve(id, a, ix),
        Some(2 | 3) => query(id, a, ix),
        Some(6) => paired(id, a, ix),
        #[cfg(feature = "binding")]
        Some(8..=13) => super::surface::dispatch(id, a, ix, &GOV),
        #[cfg(feature = "binding")]
        Some(14) => compare_surfaces(id, a, ix),
        #[cfg(feature = "finance")]
        Some(15) => super::finance::run(id, a, ix),
        #[cfg(feature = "routing")]
        Some(16) => super::routing::run(id, a, ix),
        #[cfg(feature = "refinement")]
        Some(17) => super::refinement::run(id, a, ix),
        Some(7) => {
            let [prog, data] = a else {
                return Err(ProgramError::NotEnoughAccountKeys);
            };
            require(
                ix.len() == 1 && !prog.is_writable() && !data.is_writable(),
                20,
            )?;
            set_return_data(&code(prog, data)?);
            Ok(())
        }
        _ => Err(ProgramError::InvalidInstructionData),
    }
}

fn approve(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    let [gov, owner, lane, reg, prog, data, publication] = a else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    require(
        ix.len() == 41
            && gov.key() == &GOV
            && gov.is_signer()
            && owner.is_signer()
            && reg.is_owned_by(id)
            && lane.is_owned_by(id)
            && reg.is_writable()
            && lane.is_writable()
            && publication.is_owned_by(prog.key())
            && !publication.executable(),
        24,
    )?;
    let digest = code(prog, data)?;
    let p = publication.try_borrow_data()?;
    let mut l = lane.try_borrow_mut_data()?;
    let mut r = reg.try_borrow_mut_data()?;
    require(
        ix[1..33] == digest
            && l.len() == LANE
            && &l[..8] == b"R02LANE1"
            && &l[8..40] == owner.key()
            && p.len() == PUBLICATION
            && &p[..8] == b"R02PUB01"
            && &p[8..40] == owner.key()
            && &p[129..161] == lane.key()
            && r.len() == REG
            && num(&r, 200) == num(ix, 33),
        25,
    )?;
    if num(&r, 200) == 0 {
        require(
            reg.is_signer() && r.iter().all(|&x| x == 0) && l[112..144] == [0; 32],
            26,
        )?;
    } else {
        require(
            &l[112..144] == reg.key() && &r[..8] == b"R02REG01" && &r[168..200] == lane.key(),
            27,
        )?;
    }
    let epoch = num(&r, 200)
        .checked_add(1)
        .ok_or(ProgramError::ArithmeticOverflow)?;
    r[..8].copy_from_slice(b"R02REG01");
    key(&mut r, 8, owner.key());
    key(&mut r, 40, prog.key());
    key(&mut r, 72, data.key());
    key(&mut r, 104, publication.key());
    key(&mut r, 136, &digest);
    key(&mut r, 168, lane.key());
    put(&mut r, 200, epoch);
    key(&mut l, 112, reg.key());
    Ok(())
}

#[inline(never)]
pub(super) fn query(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    let [trader, lane, reg, prog, data, publication] = a else {
        return Err(ProgramError::NotEnoughAccountKeys);
    };
    require(
        ix.len() >= 76
            && trader.is_signer()
            && a[1..].iter().all(|v| !v.is_signer() && !v.is_writable())
            && lane.is_owned_by(id)
            && reg.is_owned_by(id)
            && publication.is_owned_by(prog.key())
            && !publication.executable()
            && ix[2] <= 1
            && ix[3] == 0,
        30,
    )?;
    let n = ix[1] as usize;
    sizes(&ix[76..], n, num(ix, 36))?;
    let now = Clock::get()?.slot;
    let digest = code(prog, data)?;
    let l = lane.try_borrow_data()?;
    let r = reg.try_borrow_data()?;
    let p = publication.try_borrow_data()?;
    require(
        r.len() == REG
            && &r[..8] == b"R02REG01"
            && l.len() == LANE
            && &l[..8] == b"R02LANE1"
            && &l[112..] == reg.key()
            && &r[40..72] == prog.key()
            && &r[72..104] == data.key()
            && &r[104..136] == publication.key()
            && r[136..168] == digest
            && &r[168..200] == lane.key()
            && r[8..40] == l[8..40]
            && p.len() == PUBLICATION
            && &p[..8] == b"R02PUB01"
            && p[8..40] == l[8..40]
            && &p[129..161] == lane.key(),
        31,
    )?;
    let until = num(&p, 88)
        .checked_add(num(&p, 96))
        .ok_or(ProgramError::ArithmeticOverflow)?;
    require(
        num(ix, 4) == num(&r, 200)
            && num(ix, 12) == num(&l, 104)
            && num(ix, 20) == num(&l, 96)
            && num(ix, 28) == num(&p, 104)
            && num(&p, 88) <= now
            && now <= until
            && now <= num(ix, 52)
            && num(ix, 36) <= 2 * MAX_LOTS,
        32,
    )?;
    let mut req = Vec::with_capacity(PREFIX + 8 * n);
    req.resize(PREFIX, 0);
    req[..4].copy_from_slice(&[1, 0, ix[2], ix[3]]);
    key(&mut req, 4, id);
    key(&mut req, 36, &l[40..72]);
    key(&mut req, 68, reg.key());
    key(&mut req, 100, lane.key());
    key(&mut req, 132, &digest);
    key(&mut req, 164, trader.key());
    // Bind the full signed economic inputs and vector. Transport grouping is not an economic term.
    key(&mut req, 196, &hash(&ix[1..]).to_bytes());
    for (i, value) in [
        num(&p, 104),
        num(&r, 200),
        num(&l, 96),
        num(&l, 104),
        num(&p, 80),
        now,
        num(ix, 52),
        num(&l, 72),
        num(&l, 80),
        num(&l, 88),
        num(ix, 36),
        num(ix, 44),
    ]
    .iter()
    .enumerate()
    {
        put(&mut req, 228 + i * 8, *value);
    }
    drop(p);
    drop(r);
    drop(l);
    let batch = ix[0] == 3;
    let mut points = Vec::with_capacity(n * POINT + 8);
    points.extend_from_slice(&now.to_le_bytes());
    for chunk in ix[76..].chunks(if batch { 8 * n } else { 8 }) {
        req.truncate(PREFIX);
        req[1] = (chunk.len() / 8) as u8;
        req.extend_from_slice(chunk);
        let metas = [AccountMeta::readonly(publication.key())];
        invoke(
            &Instruction {
                program_id: prog.key(),
                accounts: &metas,
                data: &req,
            },
            &[publication],
        )?;
        let ret = get_return_data().ok_or(ProgramError::Custom(33))?;
        require(ret.program_id() == prog.key(), 33)?;
        validate(&req, ret.as_slice(), until)?;
        points.extend_from_slice(&ret.as_slice()[HEADER..]);
    }
    set_return_data(&points);
    Ok(())
}

#[inline(never)]
fn returned_digest(id: &Pubkey) -> Result<[u8; 32], ProgramError> {
    let ret = get_return_data().ok_or(ProgramError::Custom(34))?;
    require(ret.program_id() == id, 34)?;
    Ok(hash(ret.as_slice()).to_bytes())
}
#[inline(never)]
fn paired(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    let mut request = ix.to_vec();
    request[0] = 2;
    query(id, a, &request)?;
    let scalar = returned_digest(id)?;
    request[0] = 3;
    query(id, a, &request)?;
    require(returned_digest(id)? == scalar, 34)
}

#[cfg(feature = "binding")]
#[inline(never)]
fn compare_surfaces(id: &Pubkey, a: &[AccountInfo], ix: &[u8]) -> ProgramResult {
    require(a.len() == 10, 68)?;
    let mut request = ix.to_vec();
    request[0] = 2;
    query(id, &a[..6], &request)?;
    let scalar = returned_digest(id)?;
    request[0] = 3;
    query(id, &a[..6], &request)?;
    require(returned_digest(id)? == scalar, 68)?;
    request[0] = 11;
    for pair in a[6..].chunks_exact(2) {
        super::surface::observe(id, &[a[0], pair[0], pair[1]], &request)?;
        require(returned_digest(id)? == scalar, 68)?;
    }
    Ok(())
}
