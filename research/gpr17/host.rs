mod engine;
mod rules;

use engine::{mark, Cut, Eager, Generations, Source};
use rivalt_v03_core::{
    adl::full_pair,
    cross_liquidation::{self, Action},
    default::{MarketPolicy, SettlementStatus},
    risk::{portfolio, Snapshot},
    takeover::Receiver,
    Position, BPS, SCALE as U,
};

fn health(a: &Source, s: Snapshot) -> i128 {
    a.health(s, false) * 100 / (BPS * U)
}
fn check_anchors(sign: i128, pay: u8, with_second: bool) {
    // Reflect prices around 100 for the opposite-side analogue.
    let p = |price| if sign == 1 { price } else { 200 - price };
    let rows = vec![
        Source::open(sign, p(89), 12),
        Source::open(-sign, p(100), 16),
        Source::open(-sign, p(89), 10),
        Source::open(sign, p(89), 30),
        Source::open(0, 0, 0),
        Source::open(0, 0, 0),
        Source::open(0, 0, 0),
    ];
    let first = mark(p(67));
    let plan = Cut::plan(&rows, first, 11 * U, (0, 1), false);
    let mut eager = Eager(rows.clone());
    let mut g = Generations::new(rows);
    eager.commit(&plan).unwrap();
    g.commit(plan).unwrap();
    assert_eq!(g.get(1).payable, 27 * U);
    assert_eq!(g.get(2).locked, 18 * U);
    let pay_b = |p: &mut Eager, g: &mut Generations| {
        g.apply(1);
        let r = &mut p.0[1];
        assert_eq!(r.payable, 27 * U);
        r.free += r.payable;
        r.payable = 0;
        g.redeem(1);
        assert_eq!(g.get(1), *r);
    };
    if pay == 0 {
        pay_b(&mut eager, &mut g);
    }
    // Preserve cold D and R through G2. Touch only the new entrants.
    for (i, qty, cash) in [
        (0, -sign, if sign == 1 { 18 } else { 19 }),
        (4, sign, 20),
        (5, -sign, 10),
        (6, sign, 20),
    ] {
        if !with_second && i >= 5 {
            continue;
        }
        let new = Source::open(qty, p(67), cash);
        eager.0[i] = new.clone();
        g.replace_flat(i, new);
    }
    let mut s = mark(p(79));
    s.index = sign * 11500 * U / 1000000;
    s.price += s.index;
    let d = g.get(2);
    assert_eq!(d.claim(s), -12 * U);
    assert_eq!(d.free + d.claim(s) + d.locked, 16 * U);
    assert!(d.health(s, true) < 0 && d.health(s, false) > 0);
    if pay == 1 {
        pay_b(&mut eager, &mut g);
    }
    if !with_second {
        let signed: Vec<_> = (0..7).map(|i| g.get(i).claim(s)).collect();
        assert_eq!(signed.iter().sum::<i128>(), 0);
        assert!(eager
            .0
            .iter()
            .filter(|a| a.position.q != 0)
            .all(|r| r.health(s, false) > 0));
        if pay == 2 {
            pay_b(&mut eager, &mut g);
        }
        return;
    }
    let projected: Vec<_> = (0..7).map(|i| g.get(i)).collect();
    assert_eq!(eager.0, projected);
    let second = Cut::plan(&projected, s, 0, (5, 3), false);
    assert_eq!(
        (second.gross, second.budget, second.dust),
        (36 * U, 34 * U, 1)
    );
    eager.commit(&second).unwrap();
    g.commit(second).unwrap();
    assert_eq!(g.get(2).locked, 16 * U);
    assert_eq!(g.get(3).payable, 34 * U / 3);
    assert_eq!(g.get(4).locked, 34 * U / 3);
    assert_eq!(g.get(6).locked, 34 * U / 3);
    if pay == 2 {
        pay_b(&mut eager, &mut g);
    }
    for i in [6, 1, 2, 3, 4, 5, 0] {
        assert_eq!(g.get(i), eager.0[i]);
        g.apply(i);
        g.apply(i);
        assert_eq!(g.get(i), eager.0[i]);
    }
}

fn cross(c: i128, b: i128, loss: i128) {
    let q = mark(80);
    let btc = mark(b);
    let base = Source::open(1, 100, 20 - loss);
    let winner = Source::open(-1, 100, 30);
    let mut x = Source::open(1, 60, c);
    let peer = Source::open(1, 100, 0).position;
    x.peer = Some((10, peer, btc));
    let back = Source::open(-1, 60, 60);
    let legs = [(10, peer, btc), (11, x.position, q)];
    // Authenticated positions have enough funded IM at both initial entries.
    let at_entry = portfolio(c, 0, &[(10, peer, mark(100)), (11, x.position, mark(60))]).unwrap();
    assert!(at_entry.eligible >= at_entry.initial_atoms * U);
    let ok = |market| MarketPolicy {
        market,
        status: SettlementStatus::Normal,
        epoch: 0,
        revision: 1,
    };
    let observed = ok(11)
        .observe_isolated(20 - loss, base.position, q)
        .unwrap();
    assert_eq!(observed.deficit, loss * U);
    let first = full_pair(q, base.position, base.free, winner.position, 0).unwrap();
    assert_eq!(first.sacrificed_profit, loss * U);
    assert_eq!(first.aggregate_notional, (80 + loss) * U);
    let post_a = cross_liquidation::evaluate(c, 0, &legs, &[ok(10), observed.policy], 1).unwrap();
    let before = health(&x, q);
    assert!(before > 0 && post_a.action == Action::Recovered);
    let rows = vec![base, winner, x, back];
    let plan = Cut::plan(&rows, q, 0, (0, 1), false);
    let after = plan.effect(2);
    let mut p = Eager(rows.clone());
    let mut g = Generations::new(rows.clone());
    let h = health(&after, q);
    let pe = p.commit(&plan);
    let ge = g.commit(plan);
    assert_eq!(pe, ge);
    if h <= 0 {
        assert_eq!(pe, Err(vec![2]));
        assert_eq!(p.0, rows);
        assert_eq!(g.get(2), rows[2]);
    } else {
        assert!(pe.is_ok());
        assert_eq!(p.0[2], g.get(2));
    }
    // Development revision. Attempt the mandatory worst-leg transfer before
    // returning a hold. Feed the core an equivalent maintenance-only view.
    // This temporary position is never posted, used to collect or admitted.
    let mut repaired = "keep";
    if h <= 0 {
        let risk_only = Position {
            trading: after.locked.min(4 * U),
            ..after.position
        };
        let effective = [(10, peer, btc), (11, risk_only, q)];
        let receiver = Receiver {
            position: Position::default(),
            committed_cash: 30,
            reserved_cash: 0,
            max_base: 1,
            reserved_base: 0,
            stress_atoms: 1,
        };
        let step = cross_liquidation::take(
            c,
            0,
            &effective,
            &[ok(10), observed.policy],
            10,
            1,
            receiver,
            0,
        )
        .unwrap();
        assert_eq!(step.previous.normal.surplus_bps, h * BPS * U / 100);
        assert_eq!(
            (step.lots, step.source_after.q, step.receiver_after.q),
            (1, 0, 1)
        );
        assert_eq!(step.source_after.trading, (b - 100) * U);
        assert_eq!(step.receiver_after.basis, b * U);
        let mut next = rows.clone();
        next[2].peer = Some((10, step.source_after, btc));
        let joint = Cut::plan(&next, q, 0, (0, 1), false);
        let x = joint.effect(2);
        assert_eq!(x.health(q, false), step.next_normal_surplus_bps);
        assert_eq!(x.locked, after.locked);
        let mut revised_p = Eager(next.clone());
        let mut revised_g = Generations::new(next);
        let applies = revised_p.commit(&joint);
        assert_eq!(applies, revised_g.commit(joint));
        if applies.is_ok() {
            assert_eq!(revised_p.0[2], revised_g.get(2));
            repaired = "move";
        } else {
            repaired = "hold";
        }
    }
    // For reporting only: give the whole claim normal portfolio value.
    let transferable = portfolio(
        c,
        0,
        &[
            (10, peer, btc),
            (
                11,
                Position {
                    trading: after.locked,
                    ..after.position
                },
                q,
            ),
        ],
    )
    .unwrap()
    .surplus_bps
        * 100
        / (U * BPS);
    println!(
        "{c},{b},{loss},{before},{transferable},{h},{},{},{repaired}",
        after.locked * 100 / U,
        if pe.is_err() { "hold" } else { "continue" }
    );
}

fn main() {
    assert_eq!(rules::award(i128::MAX, i128::MAX, i128::MAX), None);
    assert_eq!(rules::release(i128::MAX, 2, 2), None);
    assert_eq!(rules::release(i128::MAX, 1, 1), Some(i128::MAX));
    let mut schedules = 0;
    for order in [[0, 1], [1, 0]] {
        let one = rules::add(0, order[0]).unwrap();
        assert_eq!(rules::add(one, order[0]), None);
        assert!(!rules::seal(one, true));
        assert!(rules::seal(rules::add(one, order[1]).unwrap(), true));
        for q in [1, 2, 3, 32] {
            for h in 0..=15 {
                let mut last = 0;
                for k in 0..=q {
                    let due = rules::release(h, q, k).unwrap();
                    assert!(last <= due && due <= h);
                    assert!(q * due <= h * k && h * k < q * (due + 1));
                    last = due;
                }
                assert_eq!(last, h);
                schedules += 1;
            }
        }
    }
    assert_eq!(schedules, 128);
    assert_eq!(U, 1_000_000_000_000);
    for sign in [-1, 1] {
        for pay in 0..3 {
            for second in [false, true] {
                check_anchors(sign, pay, second);
            }
        }
    }
    println!("cash,btc,loss,original,after_haircut,restricted,pledge,choice,revised");
    for c in 20..=40 {
        for b in 70..=100 {
            for loss in 1..=10 {
                cross(c, b, loss);
            }
        }
    }
}
