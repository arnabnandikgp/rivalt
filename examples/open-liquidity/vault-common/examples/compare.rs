// Independent callers stream packed economic inputs. No router or RPC dependency.
use rivalt_vault_common::epoch::{settle, Book, Member, MEMBERS};
use std::io::{self, BufRead};
fn main() {
    for l in io::stdin().lock().lines() {
        let row: Vec<u64> = l
            .unwrap()
            .split_whitespace()
            .map(|n| n.parse().unwrap())
            .collect();
        assert_eq!(row.len(), 3 + 4 * MEMBERS);
        let mut members = [Member::default(); MEMBERS];
        for (m, cols) in members.iter_mut().zip(row[3..].chunks_exact(4)) {
            m.shares = cols[0];
            m.exit = cols[1];
            m.deposit = cols[2];
            m.min_mint = cols[3];
        }
        match settle(&Book(members), row[0], row[1], row[2] != 0) {
            Err(_) => println!("refuse"),
            Ok(v) => {
                print!("{} {} {}", v.reserve, v.denominator, v.subscriptions);
                for (m, n) in v.book.0.iter().zip(v.rights) {
                    print!(" {} {} {}", m.shares, m.deposit, n);
                }
                println!();
            }
        }
    }
}
