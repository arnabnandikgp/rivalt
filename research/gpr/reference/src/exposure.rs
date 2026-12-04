//! Whole-lot apportionment on an authenticated registry in ordinal order.
//! Host research only. Callers supply eligible opposing sizes from one cutoff.
use std::cmp::Reverse;
use std::convert::TryFrom;

type Rank = (Reverse<u64>, usize);

fn quota(size: u64, bad: u64, total: u64) -> (u64, u64) {
    let product = u128::from(size) * u128::from(bad);
    let denominator = u128::from(total);
    (
        (product / denominator) as u64,
        (product % denominator) as u64,
    )
}

// Pair-sized books need only a remainder comparison and no ranking buffer.
fn two_positions(a: u64, b: u64, bad: u64) -> Option<[u64; 2]> {
    let total = a.checked_add(b)?;
    if bad == 0 || bad > total {
        return None;
    }
    let (x, ra) = quota(a, bad, total);
    let (y, rb) = quota(b, bad, total);
    let spare = bad - x - y;
    if ra >= rb {
        Some([x + spare, y])
    } else {
        Some([x, y + spare])
    }
}

struct Quotas {
    closed: Vec<u64>,
    ranks: Vec<Rank>,
    extras: usize,
}

impl Quotas {
    fn build(sizes: &[u64], bad: u64) -> Option<Self> {
        let total = sizes.iter().try_fold(0u64, |sum, &n| sum.checked_add(n))?;
        if bad == 0 || bad > total {
            return None;
        }
        let mut closed = Vec::with_capacity(sizes.len());
        let mut ranks = Vec::new();
        let mut extras = bad;
        for (ordinal, &size) in sizes.iter().enumerate() {
            let (floor, remainder) = quota(size, bad, total);
            closed.push(floor);
            extras -= floor;
            if remainder != 0 {
                ranks.push((Reverse(remainder), ordinal));
            }
        }
        Some(Self {
            closed,
            ranks,
            extras: usize::try_from(extras).ok()?,
        })
    }

    fn distribute(mut self) -> Vec<u64> {
        if self.extras != 0 {
            // Remainders sum to extras times total, and each is strictly less than total.
            self.ranks.select_nth_unstable(self.extras);
            for &(_, ordinal) in &self.ranks[..self.extras] {
                self.closed[ordinal] += 1;
            }
        }
        self.closed
    }
}

/// Close exactly `bad` whole lots. Larger fractional quotas win first, then earlier ordinals.
pub fn apportion(sizes: &[u64], bad: u64) -> Option<Vec<u64>> {
    if let [a, b] = *sizes {
        return Some(two_positions(a, b, bad)?.to_vec());
    }
    Some(Quotas::build(sizes, bad)?.distribute())
}

#[cfg(all(test, not(kani)))]
mod tests {
    use super::*;
    use std::hint::black_box;
    use std::process::Command;
    use std::time::Instant;

    #[test]
    fn rational_differential_and_full_width() {
        let script = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../proportional.py");
        let generated = Command::new("python3")
            .arg("-B")
            .arg(script)
            .arg("--vectors")
            .output()
            .unwrap();
        assert!(
            generated.status.success(),
            "{}",
            String::from_utf8_lossy(&generated.stderr)
        );
        let vectors: Vec<(Vec<u64>, u64, Vec<u64>)> =
            serde_json::from_slice(&generated.stdout).unwrap();
        assert_eq!(vectors.len(), 416);
        for (sizes, bad, expected) in vectors {
            assert_eq!(apportion(&sizes, bad), Some(expected));
        }
        let max = u64::MAX;
        assert_eq!(apportion(&[max - 1, 1], max - 1), Some(vec![max - 2, 1]));
        for (sizes, bad) in [(&[max, 1][..], 1), (&[0, 0], 1), (&[2, 1], 0), (&[2, 1], 4)] {
            assert_eq!(apportion(sizes, bad), None);
        }
    }

    #[test]
    #[ignore = "explicit release-mode host measurement"]
    fn registry_cost_and_incidence() {
        for n in [100usize, 1_000, 10_000, 100_000] {
            for shape in ["one_of_equal", "half_of_equal", "heterogeneous", "exact"] {
                let sizes: Vec<u64> = (0..n)
                    .map(|i| match shape {
                        "heterogeneous" => 1 + ((i as u64 * 7919) % 127),
                        "exact" => 2 + 2 * ((i as u64 * 7919) % 127),
                        _ => 1,
                    })
                    .collect();
                let total: u64 = sizes.iter().sum();
                let bad = match shape {
                    "one_of_equal" => 1,
                    "heterogeneous" => total / 3 + 1,
                    _ => total / 2,
                };
                // Ordered population and its total are already known. Measure only the ratio update here.
                let start = Instant::now();
                for _ in 0..8192 {
                    let (d, b) = black_box((total, bad));
                    black_box((d - b, d));
                }
                let ratio_batch_ns = start.elapsed().as_nanos();
                let mut scans = vec![];
                let mut distributions = vec![];
                let mut sorts = vec![];
                let mut summary = None;
                for i in 0..7 {
                    let start = Instant::now();
                    let quotas = Quotas::build(black_box(&sizes), black_box(bad)).unwrap();
                    scans.push(start.elapsed().as_nanos());
                    let recipients = quotas.extras;
                    let candidates = quotas.ranks.len();
                    let mut ranks = quotas.ranks.clone();
                    let mut floor = quotas.closed.clone();
                    let sort = |mut ranks: Vec<Rank>, floor: &mut [u64]| {
                        if recipients != 0 {
                            ranks.sort_unstable();
                            for &(_, idx) in &ranks[..recipients] {
                                floor[idx] += 1;
                            }
                        }
                    };
                    // Alternate order to reduce systematic cache warming of either selection method.
                    let start = Instant::now();
                    if i % 2 == 0 {
                        sort(std::mem::take(&mut ranks), &mut floor);
                        sorts.push(start.elapsed().as_nanos());
                    }
                    let t = Instant::now();
                    let allocation = quotas.distribute();
                    distributions.push(t.elapsed().as_nanos());
                    if i % 2 != 0 {
                        let t = Instant::now();
                        sort(ranks, &mut floor);
                        sorts.push(t.elapsed().as_nanos());
                    }
                    assert_eq!(allocation, floor);
                    assert_eq!(allocation.iter().sum::<u64>(), bad);
                    let errors: Vec<u128> = allocation
                        .iter()
                        .zip(&sizes)
                        .map(|(&actual, &lots)| {
                            (u128::from(actual) * u128::from(total))
                                .abs_diff(u128::from(lots) * u128::from(bad))
                        })
                        .collect();
                    assert!(errors.iter().all(|&e| e < u128::from(total)));
                    summary = Some((
                        recipients,
                        candidates,
                        allocation.iter().filter(|&&q| q > 0).count(),
                        *errors.iter().max().unwrap(),
                        errors.iter().sum::<u128>(),
                    ));
                }
                for sample in [&mut scans, &mut distributions, &mut sorts] {
                    sample.sort_unstable();
                }
                let (extras, fractional, affected, max_error, sum_error) = summary.unwrap();
                println!("GPR_LOTS {shape} {n} {total} {bad} {extras} {fractional} {affected} {max_error} {sum_error} {ratio_batch_ns} {} {} {}",
                    scans[3],distributions[3],sorts[3]);
            }
        }
    }
}
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(6)]
fn two_source_exposure_bounds() {
    let a = u64::from(kani::any::<u8>() % 4);
    let b = u64::from(kani::any::<u8>() % 4);
    let bad = u64::from(kani::any::<u8>() % 7);
    kani::assume(bad > 0 && bad <= a + b);
    let closed = two_positions(a, b, bad).unwrap();
    assert_eq!(closed.len(), 2);
    assert!(closed[0] <= a && closed[1] <= b && closed[0] + closed[1] == bad);
    let total = a + b;
    assert!((closed[0] * total).abs_diff(a * bad) < total);
    assert!((closed[1] * total).abs_diff(b * bad) < total);
    let (ra, rb) = (a * bad % total, b * bad % total);
    if ra == rb && ra != 0 {
        assert_eq!(closed[0], a * bad / total + 1);
    }
    kani::cover!(a == 1 && b == 1 && bad == 1 && closed[0] == 1);
    kani::cover!(rb > ra && closed[1] > b * bad / total);
    kani::cover!(ra == 0 && rb == 0 && bad == total);
}
