//! Small arithmetic and progress lemmas. No account or scheduler assumptions proved.
#[kani::proof]
fn complete_disjoint_census() {
    // The current book is partitioned, with exact counts and no duplicates.
    let (gone, hidden, active, cross): (u16, u16, u16, u8) = kani::any();
    let (g, h, a, w) = (
        i64::from(gone),
        i64::from(hidden),
        i64::from(active),
        i64::from(cross),
    );
    let gross = g + h + a + w;
    let expected = gross - g;
    kani::cover!(
        h == 0 && g == 1126 && w == 1 && a == 377,
        "full current book"
    );
    kani::cover!(h == 1 && a == 0, "one absent source");
    assert_eq!(expected == a + w, h == 0);
}
#[kani::proof]
fn exclusive_draw() {
    let (cap, previous, one, two, reserve): (u16, u16, u16, u16, u16) = kani::any();
    let (limit, old, a, b, f) = (
        u32::from(cap),
        u32::from(previous),
        u32::from(one),
        u32::from(two),
        u32::from(reserve),
    );
    kani::assume(old <= limit && a > 0 && b > 0 && a <= f && a <= limit - old);
    let room = (limit - old - a).min(f - a);
    kani::cover!(b == room, "last usable atom");
    kani::cover!(b > room && b <= f - a, "cash but insufficient allowance");
    assert_eq!(b <= room, a + b <= f && old + a + b <= limit);
}
#[kani::proof]
fn progress_during_a_stable_window() {
    // Three authenticated tasks in order. Duplicates and refusals are no-ops.
    let (cursor, requested, eligible): (u8, u8, bool) = kani::any();
    kani::assume(cursor <= 3);
    let commit = eligible && requested == cursor && cursor < 3;
    let next = if commit { cursor + 1 } else { cursor };
    kani::cover!(commit && next == 3, "final transfer");
    kani::cover!(eligible && requested < cursor, "stale keeper");
    assert!(next <= 3 && next >= cursor);
    assert_eq!(3 - next + u8::from(commit), 3 - cursor);
    assert!(!(eligible && requested == next && next < 3 && commit));
}
#[kani::proof]
fn current_marks_must_cover_both_sides() {
    // Two one-lot longs and two shorts. W and X in the same units.
    let (l1, l2, s1, s2, p, f): (i16, i16, i16, i16, i16, i16) = kani::any();
    let (l1, l2, s1, s2, x) = (
        i32::from(l1),
        i32::from(l2),
        i32::from(s1),
        i32::from(s2),
        i32::from(p) - i32::from(f),
    );
    let all = x >= l1.max(l2) && x <= s1.min(s2);
    let gap = (l1 - x).max(0) + (l2 - x).max(0) + (x - s1).max(0) + (x - s2).max(0);
    kani::cover!(all && l1 == x && s1 == x, "exactly solvent");
    kani::cover!(
        x == 55 && l1 == 56 && l2 == 54 && s1 > 55 && s2 > 55,
        "aggregate sign hides a deficit"
    );
    assert_eq!(all, gap == 0);
}

#[kani::proof]
fn conservative_page_edge() {
    // Tick [61.5,82), half-atom W, one or two lots, 256 buckets.
    // The reader rounds the upper edge up at implementation precision.
    let (two, weight, other): (bool, u16, u8) = kani::any();
    let q = if two { 2u32 } else { 1 };
    let w = u32::from(weight);
    kani::assume(123 * q <= w && w < 164 * q);
    let rel = w - 123 * q;
    let bucket = rel * 256 / (41 * q);
    let stored = bucket.max(u32::from(other));
    let numerator = 123 * 256 + 41 * (stored + 1);
    kani::cover!(
        two && weight == 308 && stored == 192 + 1,
        "added long in boundary tick"
    );
    kani::cover!(
        weight == 130 && !two && stored == 255,
        "old high after departure"
    );
    assert!(bucket <= 255 && numerator <= 164 * 256);
    assert!(w * 256 < q * numerator);
}
