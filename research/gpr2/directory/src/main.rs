//! Offline keeper restart. Decode every page image from the signed run and
//! emit a canonical sorted sequence of (source, generation) tuples.
use rivalt_gpr2_directory::{Rows, Tree};
use sokoban::NodeAllocatorMap;
use std::io::{Read, Write};
fn main() {
    let mut input = vec![];
    std::io::stdin().read_to_end(&mut input).unwrap();
    let mut src = input.as_slice();
    let mut out = std::io::stdout().lock();
    while !src.is_empty() {
        let (header, data) = src.split_at(16);
        let mut entries = vec![];
        if header[0] == 2 {
            let (buf, next) = data.split_at(size_of::<Tree>());
            src = next;
            let tree: Tree = bytemuck::pod_read_unaligned(buf);
            assert!(tree.is_valid_red_black_tree());
            for (key, generation) in tree.iter() {
                entries.push([key.as_slice(), &generation.to_le_bytes()].concat());
            }
        } else {
            let (buf, next) = data.split_at(size_of::<Rows>());
            src = next;
            let mask = u64::from_le_bytes(header[8..].try_into().unwrap());
            for (i, row) in buf.chunks_exact(40).enumerate() {
                let used = if header[0] == 0 {
                    mask & (1 << i) != 0
                } else {
                    i < usize::from(header[1])
                };
                if used {
                    entries.push(row.to_vec())
                }
            }
            if header[0] == 0 {
                entries.sort_unstable();
            }
        }
        assert_eq!(entries.len(), usize::from(header[1]));
        assert!(entries.windows(2).all(|p| p[0] < p[1]));
        for cell in entries {
            out.write_all(&cell).unwrap();
        }
    }
}
