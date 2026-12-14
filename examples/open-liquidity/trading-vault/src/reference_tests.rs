// A cumulative, per-owner cash-flow model independently checks the incremental numerator ledger.
use super::book::Book;
use rivalt_vault_common::epoch::LIMIT;
#[test]
fn closed_vintage_cash_flows() {
    for seed in 1..=64 {
        let mut rng = seed;
        let mut next = || {
            rng = (rng * 48271) % 2147483647u64;
            rng
        };
        let owners = [[1; 32], [2; 32], [3; 32], [4; 32]];
        let shares = owners.map(|_| 1 + next() % 50);
        let total: u64 = shares.iter().sum();
        let mut book = Book::default();
        for (who, s) in owners.into_iter().zip(shares) {
            book.subscribe(who, s).unwrap();
        }
        let mut returned = 0u64;
        let mut paid = [0u64; 4];
        let mut assigned = [0i128; 4];
        for _ in 0..100 {
            let i = (next() % 4) as usize;
            let j = (i + 1) % 4;
            let n = 1 + next() % 31;
            let available = i128::from(shares[i]) * i128::from(returned) + assigned[i]
                - i128::from(paid[i]) * i128::from(total);
            match next() % 3 {
                0 => {
                    book.distribute(n).unwrap();
                    returned += n;
                }
                1 => {
                    let ok = i128::from(n * total) <= available;
                    assert_eq!(book.claim(owners[i], n).is_ok(), ok);
                    if ok {
                        paid[i] += n;
                    }
                }
                _ => {
                    let ok = i128::from(n) <= available;
                    assert_eq!(book.assign(owners[i], owners[j], n.into()).is_ok(), ok);
                    if ok {
                        assigned[i] -= i128::from(n);
                        assigned[j] += i128::from(n);
                    }
                }
            }
            assert_eq!(book.escrow, returned - paid.iter().sum::<u64>());
            assert_eq!(book.supply, total);
            for k in 0..4 {
                assert_eq!(
                    book.investors[k].credit as i128,
                    i128::from(shares[k]) * i128::from(returned) + assigned[k]
                        - i128::from(paid[k] * total)
                );
            }
        }
    }
}
#[test]
fn speculative_inflows_do_not_mint_units() {
    let mut b = Book::default();
    assert!(b.distribute(5).is_err());
    b.subscribe([1; 32], LIMIT).unwrap();
    assert!(b.subscribe([2; 32], 1).is_err());
    assert_eq!(b.cancel([1; 32]).unwrap(), LIMIT);
    assert_eq!(b.supply, 0);
    assert!(b.cancel([1; 32]).is_err());
}
