use rivalt_v03_core::{
    default::{MarketPolicy, SettlementStatus},
    obligations::{
        live::{Record, Register},
        payment::{Backing, BeneficiaryScan, Claim},
        scan::Scope,
        Contribution, Layout, SlotState,
    },
    risk::Snapshot,
    Position, SCALE,
};

pub const SCOPE: Scope = Scope {
    layout: Layout {
        market: 1,
        shards: 1,
    },
    epoch: 1,
    policy: 2,
};

pub fn snapshot() -> Snapshot {
    Snapshot {
        price: 150 * SCALE,
        index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
    }
}

pub fn backing() -> Backing {
    Backing {
        policy: MarketPolicy {
            market: 1,
            status: SettlementStatus::Pending,
            epoch: 1,
            revision: 2,
        },
        isolated_default: true,
        cross_holds: 0,
        pool_units: 100 * SCALE as u128,
        dust_units: 0,
        insurance_refund_units: 0,
        unfinished_cases: 0,
        vault_atoms: 312,
        active_atoms: 202,
        posted_fee_atoms: 3,
        settlement_atoms: 107,
        other_settlement_units: 7 * SCALE as u128,
    }
}

pub fn claim(key: u8) -> Claim {
    let state = SlotState {
        position: Position {
            trading: 60 * SCALE,
            funding: -10 * SCALE,
            ..Position::default()
        },
        ..SlotState::default()
    };
    Claim {
        record: Record {
            address: [key; 32],
            market: 1,
            shard: 0,
            generation: 2,
            value: Contribution::slot(state).unwrap(),
        },
        state,
        cash: 100,
        requested: 50,
        minimum: 50,
    }
}

pub fn register() -> Register {
    let mut r = Register::new(SCOPE.layout, 0, 1).unwrap();
    for k in [1, 2] {
        r = r.replace(r.directory(), None, claim(k).record).unwrap();
    }
    r
}

pub fn scan(r: Register, rows: &[Record], id: u8) -> BeneficiaryScan {
    let mut pass = BeneficiaryScan::start(SCOPE, r, [id; 32]).unwrap();
    for row in rows {
        pass = pass.advance(SCOPE, r, &[*row]).unwrap();
    }
    pass
}
