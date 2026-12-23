mod math;
use math::*;

// One arbitrary member deletion. A row counted in the class must have its
// signed quantity in the class. The actual count need never be stored.
#[kani::proof]
fn conservative_removal() {
    let known: u32 = kani::any();
    let true_count: u32 = kani::any();
    let is_member: bool = kani::any();
    let q: i128 = kani::any();
    kani::assume(known <= true_count);
    kani::assume(!is_member || (true_count > 0 && (q == 1 || q == 2 || q == -1)));
    let left = remove_possible(known, q);
    assert!(left <= true_count - u32::from(is_member));
    if q < -1 {
        assert_eq!(known, left);
    }
    kani::cover!(known == true_count && is_member && q == -1 && left > 0);
    kani::cover!(known == 0 && q == 1 && !is_member);
    kani::cover!(known == 375 && q == -1877);
}

#[kani::proof]
fn authenticated_addition() {
    let known: u32 = kani::any();
    let actual: u32 = kani::any();
    let population: u32 = kani::any();
    kani::assume(known <= actual && actual < population);
    let n = include_verified(known, population).unwrap();
    assert!(n <= actual + 1);
    assert_eq!(n == population, known == population - 1);
    kani::cover!(population == 10000 && n == population);
}

// The one separately validated large short is not a member of the class.
#[kani::proof]
fn coverage_implies_all() {
    let bound: u32 = kani::any();
    let actual: u32 = kani::any();
    let population: u32 = kani::any();
    let exceptional: u32 = kani::any();
    kani::assume(exceptional <= 1 && population >= exceptional);
    kani::assume(bound <= actual && actual <= population - exceptional);
    kani::assume(bound == population - exceptional);
    assert_eq!(actual, population - exceptional);
    kani::cover!(exceptional == 1 && bound == 375);
}

// Per-round potential in uniform work units. This bound does not apply
// if the keeper cannot land or a measured round dirties at least its service.
#[kani::proof]
fn dirty_work_drains() {
    let dirty: u32 = kani::any();
    let invalidated: u32 = kani::any();
    let service: u32 = kani::any();
    kani::assume(dirty > 0 && invalidated < service);
    let remaining = (u64::from(dirty) + u64::from(invalidated)).saturating_sub(u64::from(service));
    assert!(remaining < u64::from(dirty));
    kani::cover!(dirty == 1500 && service == 10 && invalidated == 9);
}
