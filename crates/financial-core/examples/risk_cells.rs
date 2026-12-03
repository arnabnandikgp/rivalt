//! Line interface for independent cell and risk interval differential checks.
use rivalt_v03_core::{
    cohort::{Cohort, MemberChange},
    risk::{classify_interval, Contribution, Snapshot},
};
use std::io::{self, BufRead};

fn member(v: &[i128]) -> Option<Contribution> {
    (v[0] != 0).then_some(Contribution {
        q: v[0],
        w: v[1],
        cash: v[2],
    })
}
fn main() {
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let nums: Vec<i128> = line
            .split_ascii_whitespace()
            .map(|n| n.parse().unwrap())
            .collect();
        let cell = Cohort {
            members: nums[0].try_into().unwrap(),
            generation: nums[1].try_into().unwrap(),
            q: nums[2],
            w: nums[3],
            cash: nums[4].try_into().unwrap(),
        };
        let cap = nums[5].try_into().unwrap();
        let mask = nums[6].try_into().unwrap();
        let offset = nums[7].try_into().unwrap();
        let snapshot = Snapshot {
            price: nums[8],
            index: nums[9],
            maintenance_bps: nums[10],
            initial_bps: nums[10],
        };
        let long = nums[11] > 0;
        let lower = nums[12];
        let upper = nums[13];
        assert_eq!((nums.len() - 14) % 7, 0);
        let changes: Vec<_> = nums[14..]
            .chunks_exact(7)
            .map(|row| MemberChange {
                before: member(row).map(|m| (m, row[3].try_into().unwrap())),
                after: member(&row[4..]),
            })
            .collect();
        let Ok(post) = cell.apply(&changes, cap) else {
            println!("rejected");
            continue;
        };
        let class = classify_interval(long, lower, upper, snapshot).unwrap();
        println!(
            "{} {} {} {} {} {} {:?}",
            post.members,
            post.generation,
            post.q,
            post.w,
            post.cash,
            post.occupancy(mask, offset).unwrap(),
            class
        );
    }
}
