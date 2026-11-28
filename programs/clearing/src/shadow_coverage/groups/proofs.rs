use super::*;

fn row(id: u64) -> CoverageMember {
    let lots = [kani::any::<i8>(), kani::any::<i8>()];
    kani::assume(lots.iter().all(|value| (-2..=2).contains(value)));
    let cash = u64::from(kani::any::<bool>());
    let fixed = [kani::any::<i8>(), kani::any::<i8>()];
    CoverageMember {
        id,
        cash,
        lots: lots.map(i64::from),
        fixed: fixed
            .map(|offset| i128::from(offset) - i128::from(cash) * financial_core::SCALE / 2),
    }
}

fn prices() -> [[i128; 2]; 2] {
    let endpoints: [[i8; 2]; 2] = kani::any();
    kani::assume(endpoints.iter().all(|pair| pair[0] <= pair[1]));
    endpoints.map(|pair| pair.map(i128::from))
}

/// Exact debt at a symbolic point in the admitted rectangle, in scaled collateral atoms.
#[kani::proof]
#[kani::unwind(20)]
fn covered_row_can_pay_both_debts() {
    let member = row(0);
    let group = Group::rebuild(std::slice::from_ref(&member), 1).unwrap();
    let bounds = prices();
    let point = [kani::any::<i8>(), kani::any::<i8>()].map(i128::from);
    for market in 0..2 {
        kani::assume(bounds[market][0] <= point[market] && point[market] <= bounds[market][1]);
    }
    if group.covers(bounds) {
        let mut debt = 0;
        for market in 0..2 {
            debt +=
                (-(member.fixed[market] + i128::from(member.lots[market]) * point[market])).max(0);
        }
        assert!(debt <= i128::from(member.cash) * financial_core::SCALE);
        kani::cover!(member.lots[0] == -2 && member.lots[1] == 1 && debt > 0);
    }
}

#[kani::proof]
#[kani::unwind(20)]
fn adding_a_row_preserves_each_members_bound() {
    let members = [row(0), row(1)];
    let bounds = prices();
    let pair = Group::rebuild(&members, 1).unwrap().covers(bounds);
    for member in &members {
        let individual = Group::rebuild(std::slice::from_ref(member), 1).unwrap();
        assert!(!pair || individual.covers(bounds));
    }
    kani::cover!(pair && members[0].lots[0] != members[1].lots[0]);
}
