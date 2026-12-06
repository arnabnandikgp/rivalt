use super::*;

fn encode(regions: &[(u32, u32, u32)], stride: usize) -> Vec<u8> {
    let mut bytes = Vec::new();
    for &(end, offset, slope) in regions {
        bytes.extend_from_slice(&end.to_le_bytes());
        bytes.extend_from_slice(&offset.to_le_bytes());
        if stride == 12 {
            bytes.extend_from_slice(&slope.to_le_bytes());
        }
    }
    bytes
}

#[test]
fn validated_publication_boundaries() {
    let valid = encode(&[(1, 0, 0), (100_000_000, 1, 1)], 12);
    let quote = Shape {
        sparse: false,
        bids: &valid,
        asks: &valid,
        stride: 12,
    };
    assert_eq!(quote.max_offset(&valid), Ok(99_999_999));
    for regions in [
        vec![(0, 1, 0)],
        vec![(4, 1, 2), (6, 6, 0)],
        vec![(2, 0, u32::MAX)],
        vec![(100_000_001, 1, 0)],
        vec![(1, 1_000_000_000, 0)],
    ] {
        assert!(quote.max_offset(&encode(&regions, 12)).is_err());
    }
    for (kind, n, m) in [(3, 1, 1), (1, 0, 1), (1, 65, 1), (1, 1, 65)] {
        assert!(Shape::decode(kind, n, m, &[0; 32]).is_err());
    }
    assert_eq!(
        Shape::decode(2, 1, 1, &[0; 16]).is_ok(),
        cfg!(feature = "routing")
    );
    if cfg!(feature = "routing") {
        let table = encode(&[(1, 10, 0), (4, 3, 0)], 8);
        let shape = Shape::decode(2, 1, 1, &table).unwrap();
        assert_eq!(shape.max_offset(&table), Ok(10));
        assert!(shape
            .max_offset(&encode(&[(2, 10, 0), (2, 0, 0)], 8))
            .is_err());
    }
    assert!(Shape::decode(1, 1, 1, &[0; 23]).is_err());
    assert!(check_anchor(1, 1, MAX_PRICE).is_ok());
    assert!(check_anchor(MAX_PRICE, 1, MAX_PRICE).is_ok());
    assert!(check_anchor(MAX_PRICE + 1, 1, MAX_PRICE).is_err());
    let flat = encode(&[(100_000_000, 0, 0)], 12);
    assert_eq!(
        Cursor::new(&flat, 12, 0).gross(MAX_LOTS, MAX_PRICE, true, MAX_LOTS),
        Some(100_000_000_000_000_000)
    );
}

#[test]
fn sorted_curve_walk_matches_individual_lots() {
    let mut seed = 0x02402026_u32;
    let mut draw = |max: u32| {
        seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
        (seed >> 8) % max
    };
    for profile in [0, 1] {
        let stride = if profile == 0 { 8 } else { 12 };
        for _ in 0..512 {
            let mut regions = Vec::new();
            let mut marginal = Vec::new();
            let mut previous = 0;
            for _ in 0..1 + draw(8) {
                let length = 1 + draw(9);
                let off = previous + draw(4);
                let slope = if profile == 0 { 0 } else { draw(6) };
                marginal.extend((0..length).map(|i| u64::from(off + i * slope)));
                previous = off + (length - 1) * slope;
                regions.push((marginal.len() as u32, off, slope));
            }
            let data = encode(&regions, stride);
            let shape = Shape {
                sparse: false,
                bids: &data,
                asks: &data,
                stride,
            };
            assert_eq!(shape.max_offset(&data), Ok(*marginal.last().unwrap()));
            let used = draw(marginal.len() as u32 + 3) as usize;
            let room = u64::from(draw(marginal.len() as u32 + 2));
            for ask in [false, true] {
                let mut cursor = Cursor::new(&data, stride, used as u64);
                for q in 1..=marginal.len() + 2 {
                    let expected = marginal
                        .get(used..used + q)
                        .filter(|_| q as u64 <= room)
                        .map(|slice| {
                            slice
                                .iter()
                                .map(|&v| if ask { 1000 + v } else { 1000 - v })
                                .sum()
                        });
                    assert_eq!(cursor.gross(q as u64, 1000, ask, room), expected);
                }
            }
        }
    }
}

#[cfg(kani)]
#[kani::proof]
#[kani::unwind(12)]
fn affine_cursor_matches_two_queries() {
    let used: u8 = kani::any();
    let q: u8 = kani::any();
    let next: u8 = kani::any();
    let cap: u8 = kani::any();
    let off: u8 = kani::any();
    let slope: u8 = kani::any();
    let ask: bool = kani::any();
    kani::assume(
        used <= 3 && q >= 1 && q < next && next <= 4 && cap <= 4 && off <= 4 && slope <= 3,
    );
    let mut region = [0u8; 12];
    region[0] = 3;
    region[4] = off;
    region[8] = slope;
    let mut cursor = Cursor::new(&region, 12, used.into());
    for size in [q, next] {
        let got = cursor.gross(size.into(), 17, ask, cap.into());
        let want = if used + size > 3 || size > cap {
            None
        } else {
            let mut sum = 0u64;
            for i in used..used + size {
                let delta = u64::from(off) + u64::from(i) * u64::from(slope);
                sum += if ask { 17 + delta } else { 17 - delta };
            }
            Some(sum)
        };
        assert_eq!(got, want);
        kani::cover!(got.is_some() && ask && slope > 0, "sloped ask available");
        kani::cover!(got.is_some() && !ask && used > 0, "consumed bid available");
        kani::cover!(
            got.is_none() && used + size <= 3,
            "inventory cap unavailable"
        );
    }
}
