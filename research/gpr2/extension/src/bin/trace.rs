use rivalt_gpr2_extension::Terms;
use std::io::{self, BufRead};
fn main() {
    for line in io::stdin().lock().lines() {
        let v: Vec<i128> = line
            .unwrap()
            .split_whitespace()
            .map(|x| x.parse().unwrap())
            .collect();
        let t = Terms {
            open: v[0] as u128,
            free: v[1] as u128,
            reserve: v[2] as u128,
            gross: v[3] as u128,
        };
        let mut r = t.begin(v[4]).unwrap();
        print!("{}", r.credit());
        for &q in &v[5..] {
            if let Some(a) = r.advance(t, q) {
                print!(" {}", a.credit());
                r = a;
            } else {
                print!(" x");
            }
        }
        println!();
    }
}
