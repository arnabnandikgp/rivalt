#![cfg(feature = "local-unified")]
use ::rivalt_v03_clearing::{
    recovery::{Image, Reader},
    *,
};
use anchor_lang::{prelude::*, BorshConfig};
use rivalt_v03_core::{obligations::Contribution, SCALE};

fn pack<T: SchemaWrite<BorshConfig, Src = T> + Space + Discriminator>(record: &T) -> Vec<u8> {
    let mut bytes = vec![0; 8 + T::INIT_SPACE];
    bytes[..8].copy_from_slice(T::DISCRIMINATOR);
    T::write(&mut bytes[8..], record).unwrap();
    bytes
}

fn address(seeds: &[&[u8]]) -> (Address, u8) {
    find_program_address(seeds, &ID)
}

fn image(key: Address, data: &[u8]) -> Image<'_> {
    Image {
        address: key,
        owner: ID,
        executable: false,
        data,
    }
}

const MARKET: u32 = 7;
fn domain() -> Address {
    address(&[b"domain", &0u16.to_le_bytes()]).0
}

fn reader() -> Reader {
    let (key, bump) = address(&[b"risk_layout", &MARKET.to_le_bytes()]);
    let layout = RiskLayout {
        version: VERSION,
        bump,
        domain: domain(),
        market: MARKET,
        tick_width: 100,
        shards: 8,
        cohort_base_cap: 50,
    };
    let data = pack(&layout);
    let input = image(key, &data);
    assert!(Reader::new(domain(), MARKET + 1, input).is_err());
    assert!(Reader::new(
        domain(),
        MARKET,
        Image {
            owner: domain(),
            ..input
        }
    )
    .is_err());
    assert!(Reader::new(
        domain(),
        MARKET,
        Image {
            executable: true,
            ..input
        }
    )
    .is_err());
    assert!(Reader::new(domain(), MARKET, image(key, &data[1..])).is_err());
    Reader::new(domain(), MARKET, input).unwrap()
}

fn root(mode: u8) -> (Address, Margin) {
    let owner = Address::default();
    let (key, bump) = address(&[b"margin", owner.as_ref(), &12u32.to_le_bytes()]);
    (
        key,
        Margin {
            version: VERSION,
            bump,
            domain: domain(),
            owner,
            id: 12,
            mode,
            kind: 0,
            home_shard: 0,
            closed: 0,
            cash: 1000,
            reserved: 0,
            children: u16::from(mode == 0),
            sequence: 1,
            delegate: owner,
            delegate_expiry: 0,
            delegate_flags: 0,
            slots: vec![],
            liquidation_session: 0,
        },
    )
}

fn credit(amount: i128) -> Slot {
    Slot {
        market: MARKET,
        generation: 2,
        trading: amount * SCALE,
        ..Slot::default()
    }
}

#[test]
fn settlement_claim_survives_empty_cash_and_closed_history_cannot_erase_it() {
    let reader = reader();
    let (root_key, m) = root(0);
    let root_data = pack(&m);
    let root = image(root_key, &root_data);
    let (key, bump) = address(&[
        b"iso",
        root_key.as_ref(),
        &MARKET.to_le_bytes(),
        &0u16.to_le_bytes(),
    ]);
    let mut position = Isolated {
        version: VERSION,
        bump,
        margin: root_key,
        sub_id: 0,
        closed: 0,
        cash: 0,
        core: credit(50),
        funded_remainder: 0,
    };
    let bytes = pack(&position);
    let observed = reader.isolated(root, image(key, &bytes)).unwrap();
    assert_eq!(observed.shard, position_shard(key, MARKET, 8).unwrap());
    assert_ne!(observed.contribution, Contribution::EMPTY);
    assert!(reader.isolated(root, image(root_key, &bytes)).is_err());
    position.closed = 1;
    assert!(reader.isolated(root, image(key, &pack(&position))).is_err());
    position.core = credit(0);
    assert_eq!(
        reader
            .isolated(root, image(key, &pack(&position)))
            .unwrap()
            .contribution,
        Contribution::EMPTY
    );
    position.closed = 0;
    position.core.open_orders = 1;
    assert_ne!(
        reader
            .isolated(root, image(key, &pack(&position)))
            .unwrap()
            .contribution,
        Contribution::EMPTY
    );
    position.core.open_orders = 0;
    position.funded_remainder = 1;
    assert_ne!(
        reader
            .isolated(root, image(key, &pack(&position)))
            .unwrap()
            .contribution,
        Contribution::EMPTY
    );
}

#[test]
fn a_portfolio_does_not_move_peer_credit_or_shared_cash_into_the_target_pool() {
    let reader = reader();
    let (key, mut m) = root(1);
    let mut peer = credit(150);
    peer.market = MARKET - 1;
    m.slots = vec![peer];
    assert!(reader.cross(image(key, &pack(&m))).is_err());
    m.slots.push(credit(0));
    let empty = reader.cross(image(key, &pack(&m))).unwrap();
    assert_eq!(empty.contribution, Contribution::EMPTY);
    m.slots[1] = credit(15);
    let first = reader.cross(image(key, &pack(&m))).unwrap();
    assert_ne!(first.contribution, Contribution::EMPTY);
    m.cash += 100;
    m.slots[0].trading = 0;
    assert_eq!(reader.cross(image(key, &pack(&m))).unwrap(), first);
    m.slots.reverse();
    assert!(reader.cross(image(key, &pack(&m))).is_err());
    m.slots = vec![credit(1), credit(2)];
    assert!(reader.cross(image(key, &pack(&m))).is_err());
}

#[test]
fn completed_materialization_still_waits_for_receipt_finalization() {
    let reader = reader();
    let source_page = address(&[
        b"tick",
        &MARKET.to_le_bytes(),
        &[1],
        &2u16.to_le_bytes(),
        &4i64.to_le_bytes(),
    ])
    .0;
    let origin = ReceiptKey {
        source_page,
        risk_shard: 2,
        side: 1,
        page_id: 4,
        offset: 3,
        incarnation: 1,
        generation: 5,
    };
    let domain = domain();
    let (key, bump) = address(&[
        b"receipt",
        domain.as_ref(),
        source_page.as_ref(),
        &[3],
        &1u64.to_le_bytes(),
        &5u64.to_le_bytes(),
    ]);
    let (settle, sb) = address(&[b"receipt_settle", key.as_ref()]);
    let receipt = LiquidationReceipt {
        version: VERSION,
        bump,
        domain,
        market: MARKET,
        origin,
        receiver: Address::default(),
        width: 1,
        price: 100 * SCALE,
        funding_index: 0,
        initial_bps: 1000,
        maintenance_bps: 500,
        funding_epoch: 0,
        policy_revision: 1,
        slot: 1,
        cell: Cohort {
            members: 1,
            generation: 5,
            q: -1,
            w: 0,
            cash: 0,
        },
        active_atoms: 0,
        pool_before: 0,
        draw_atoms: 0,
        claim_bound: 0,
        refund_bound: 0,
        equity: 0,
        deficit_bound: 0,
    };
    let mut progress = LiquidationSettlement {
        version: VERSION,
        bump: sb,
        receipt: key,
        remaining: 0,
        signed_remaining: 0,
        paid_units: 0,
        written_off_units: 0,
        finalized: false,
        sequence: 3,
    };
    let bytes = pack(&receipt);
    let project =
        |p: &LiquidationSettlement| reader.receipt(image(key, &bytes), image(settle, &pack(p)));
    assert_eq!(
        project(&progress).unwrap().contribution,
        Contribution::RECEIPT
    );
    progress.finalized = true;
    assert_eq!(
        project(&progress).unwrap().contribution,
        Contribution::EMPTY
    );
    progress.remaining = 1;
    assert!(project(&progress).is_err());
    progress.remaining = 0;
    progress.receipt = settle;
    assert!(project(&progress).is_err());
}
