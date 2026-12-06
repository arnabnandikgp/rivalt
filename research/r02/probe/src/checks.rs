// Tests operate on the gateway's actual bounded response parser.
use super::*;

fn fixture(count: usize) -> (Vec<u8>, Vec<u8>) {
    let mut req = vec![0; PREFIX + count * 8];
    req[0] = 1;
    req[1] = count as u8;
    put(&mut req, 308, count as u64);
    put(&mut req, 252, 7);
    put(&mut req, 260, 9);
    put(&mut req, 268, 10);
    let mut rsp = vec![0; HEADER + count * POINT];
    rsp[0] = 1;
    rsp[2] = count as u8;
    put(&mut rsp, 36, 7);
    put(&mut rsp, 44, 9);
    put(&mut rsp, 52, 20);
    for i in 0..count {
        put(&mut req, PREFIX + i * 8, 1 + i as u64);
        put(&mut rsp, HEADER + i * POINT, 1 + i as u64);
        put(&mut rsp, HEADER + i * POINT + 8, 100 * (1 + i as u64));
    }
    key(&mut rsp, 4, &hash(&req).to_bytes());
    (req, rsp)
}

#[test]
fn exact_sized_responses_and_corruptions() {
    for n in [1, 4, 8, 16, 32] {
        let (req, rsp) = fixture(n);
        assert!(validate(&req, &rsp, 20).is_ok());
        for cut in 0..rsp.len() {
            assert!(validate(&req, &rsp[..cut], 20).is_err());
        }
        for cut in 0..req.len() {
            assert!(validate(&req[..cut], &rsp, 20).is_err());
        }
        for off in (0..HEADER)
            .chain((0..n).flat_map(|i| (0..8).chain(16..24).map(move |j| HEADER + i * POINT + j)))
        {
            let mut corrupt = rsp.clone();
            corrupt[off] ^= 0x80;
            assert!(validate(&req, &corrupt, 20).is_err(), "{n}/{off}");
        }
        for g in [0, 1_000_000_001] {
            let mut corrupt = rsp.clone();
            put(&mut corrupt, HEADER + 8, g);
            assert!(validate(&req, &corrupt, 20).is_err());
        }
        let mut unavailable = rsp.clone();
        unavailable[HEADER + 16] = 1;
        put(&mut unavailable, HEADER + 8, 0);
        assert!(validate(&req, &unavailable, 20).is_ok());
        let mut excess = rsp.clone();
        excess.push(0);
        assert!(validate(&req, &excess, 20).is_err());
    }
}

#[cfg(kani)]
#[kani::proof]
#[kani::unwind(43)]
fn single_point_binding() {
    // One point, two possible sizes. Symbolic economic units and bounded arbitrary mutation.
    // Supply the expected digest directly: this contract does not prove SHA-256 properties.
    let n: u8 = kani::any();
    kani::assume(n == 1 || n == 2);
    let mut req = [0u8; PREFIX + 8];
    req[0] = 1;
    req[1] = 1;
    put(&mut req, 308, 2);
    put(&mut req, PREFIX, n as u64);
    let mut rsp = [0u8; HEADER + POINT];
    rsp[0] = 1;
    rsp[2] = 1;
    let g: u64 = kani::any();
    let status: u8 = kani::any();
    let size: u8 = kani::any();
    let padding: u8 = kani::any();
    let tag: u8 = kani::any();
    put(&mut rsp, HEADER, size as u64);
    put(&mut rsp, HEADER + 8, g);
    rsp[HEADER + 16] = status;
    rsp[HEADER + 17] = padding;
    rsp[4] = tag;
    let got = validate_bound(&req, &rsp, 0, &[0; 32]).is_ok();
    let expected = size == n
        && tag == 0
        && padding == 0
        && ((status == 1 && g == 0)
            || (status == 0 && g >= 1 && g <= u64::from(n) * 1_000_000_000));
    assert_eq!(got, expected);
    kani::cover!(got && status == 0, "available point");
    kani::cover!(got && status == 1, "cooperative unavailable");
    kani::cover!(!got && tag != 0, "wrong binding");
}
