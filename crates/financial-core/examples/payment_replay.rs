//! Differential-test adapter. Read a prefix amount, target, request and minimum.
//! A new two-creditor book is used for each row. No program or wallet.
#[path = "support/payment_book.rs"]
mod payment_book;
use payment_book::*;
use rivalt_v03_core::obligations::payment::plan;
use std::io::{self, BufRead};

fn main() {
    for line in io::stdin().lock().lines() {
        let row = line.unwrap();
        let args: Vec<u64> = row.split_whitespace().map(|v| v.parse().unwrap()).collect();
        let [prefix, target, requested, minimum] = args[..] else {
            panic!("expected four inputs")
        };
        assert!(prefix < 50 && (1..=2).contains(&target));
        let mut claims = [claim(1), claim(2)];
        let mut r = register();
        let mut b = backing();
        for (key, amount, min) in [(1, prefix, prefix), (target, requested, minimum)] {
            if amount == 0 {
                continue;
            }
            let which = usize::try_from(key - 1).unwrap();
            let guard = scan(r, &[claims[0].record, claims[1].record], key as u8);
            let c = &mut claims[which];
            c.requested = amount;
            c.minimum = min;
            match plan(SCOPE, b, &[r], &[guard.scan()], guard, snapshot(), *c) {
                Ok(out) => {
                    b = out.backing;
                    r = out.register;
                    c.cash = out.transfer.cash.try_into().unwrap();
                    c.record = out.member;
                    c.state.position = out.transfer.position;
                }
                Err(rivalt_v03_core::Error::Minimum) => (),
                Err(e) => panic!("unexpected refusal {e:?}"),
            }
        }
        println!(
            "{} {} {} {}",
            claims[0].cash,
            claims[1].cash,
            b.pool_units / (rivalt_v03_core::SCALE as u128),
            r.directory().members
        );
    }
}
