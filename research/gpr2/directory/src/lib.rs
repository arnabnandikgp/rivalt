//! A single preloaded page of discoverable financial identities. No cash
//! instruction, no public initializer and no authority to certify a seal.
pub const N: usize = 64;
pub type Tree = sokoban::RedBlackTree<[u8; 32], u64, N>;
pub type Rows = [[u8; 40]; N];

#[cfg(feature = "bank")]
mod local {
    use super::*;
    use sokoban::NodeAllocatorMap;
    use solana_account_info::AccountInfo;
    use solana_program_entrypoint::entrypoint;
    use solana_program_error::ProgramError;
    use solana_pubkey::Pubkey;
    entrypoint!(process);
    type R<T> = Result<T, ProgramError>;

    const ADD: u8 = 0;
    const DROP: u8 = 1;
    const CHECK: u8 = 2;
    fn check(ok: bool, id: u32) -> R<()> {
        if ok {
            Ok(())
        } else {
            Err(ProgramError::Custom(id))
        }
    }

    fn process(pid: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> R<()> {
        let [page, source, auth] = accounts else {
            return Err(ProgramError::NotEnoughAccountKeys);
        };
        let Some((&op, rev)) = data.split_first() else {
            return Err(ProgramError::InvalidInstructionData);
        };
        check(
            op <= CHECK && page.owner == pid && source.owner == pid && page.key != source.key,
            1,
        )?;
        let mut s = source.try_borrow_mut_data()?;
        check(
            s.len() == 80
                && &s[..32] == page.key.as_ref()
                && &s[32..64] == auth.key.as_ref()
                && auth.is_signer,
            2,
        )?;
        let generation = u64::from_le_bytes(s[64..72].try_into().unwrap());
        let slot = s[72] as usize;
        check(generation.to_le_bytes() == rev, 3)?;
        check(if op == ADD { slot == 255 } else { slot < N }, 4)?;
        let key = source.key.to_bytes();
        let mut p = page.try_borrow_mut_data()?;
        check(
            p.len() >= 16 && (op == CHECK || (source.is_writable && page.is_writable)),
            5,
        )?;
        let (header, body) = p.split_at_mut(16);
        let count = header[1] as usize;
        check(count <= N && (op != ADD || count < N), 6)?;
        let mut placed = 0;
        if header[0] == 2 {
            let tree: &mut Tree =
                bytemuck::try_from_bytes_mut(body).map_err(|_| ProgramError::InvalidAccountData)?;
            check(tree.len() == count, 7)?;
            if header[2] == 0 {
                check(count == 0 && op == ADD, 8)?;
                tree.initialize();
                header[2] = 1;
            }
            match op {
                ADD => {
                    tree.insert(key, generation)
                        .ok_or(ProgramError::Custom(9))?;
                }
                DROP => check(tree.remove(&key) == Some(generation), 10)?,
                _ => check(tree.get(&key) == Some(&generation), 10)?,
            }
        } else {
            let rows: &mut Rows =
                bytemuck::try_from_bytes_mut(body).map_err(|_| ProgramError::InvalidAccountData)?;
            let mut value = [0u8; 40];
            value[..32].copy_from_slice(&key);
            value[32..].copy_from_slice(&generation.to_le_bytes());
            if header[0] == 0 {
                let mut mask = u64::from_le_bytes(header[8..16].try_into().unwrap());
                check(mask.count_ones() as usize == count, 11)?;
                if op == ADD {
                    placed = mask.trailing_ones() as usize;
                    rows[placed] = value;
                    mask |= 1u64 << placed;
                } else {
                    check(mask & (1u64 << slot) != 0 && rows[slot] == value, 10)?;
                    if op == DROP {
                        mask &= !(1u64 << slot);
                        rows[slot] = [0; 40];
                    }
                }
                if op != CHECK {
                    header[8..16].copy_from_slice(&mask.to_le_bytes());
                }
            } else {
                check(header[0] == 1, 12)?;
                match (op, rows[..count].binary_search_by(|r| r[..32].cmp(&key))) {
                    (ADD, Err(i)) => {
                        rows.copy_within(i..count, i + 1);
                        rows[i] = value;
                    }
                    (DROP | CHECK, Ok(i)) => {
                        check(rows[i] == value, 10)?;
                        if op == DROP {
                            rows.copy_within(i + 1..count, i);
                            rows[count - 1] = [0; 40];
                        }
                    }
                    _ => return Err(ProgramError::Custom(10)),
                }
            }
        }
        if op == ADD {
            header[1] += 1;
            s[72] = placed as u8;
        }
        if op == DROP {
            header[1] -= 1;
            s[72] = 255;
            let next = generation.checked_add(1).ok_or(ProgramError::Custom(13))?;
            s[64..72].copy_from_slice(&next.to_le_bytes());
        }
        Ok(())
    }
}
