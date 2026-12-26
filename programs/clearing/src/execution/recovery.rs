//! Project canonical unified clearing records into flat-recovery contributions.
//! Supply all images from the same bank. This reader checks local consistency,
//! not provenance or completeness of an RPC response. It cannot lift a hold.
use super::*;
use anchor_lang::AccountDeserialize;
use rivalt_v03_core::obligations::{live::Record, Contribution as Item, Layout, SlotState};

#[derive(Clone, Copy)]
pub struct Image<'a> {
    pub address: Address,
    pub owner: Address,
    pub executable: bool,
    pub data: &'a [u8],
}

impl Image<'_> {
    fn decode<T: AccountDeserialize + Space>(&self) -> Result<T> {
        require!(
            self.owner == ID && !self.executable && self.data.len() == 8 + T::INIT_SPACE,
            Fault::Version
        );
        T::try_deserialize(&mut &self.data[..]).map_err(|_| Fault::Version.into())
    }

    fn canonical(&self, seeds: &[&[u8]], bump: u8) -> Result<()> {
        require!(
            find_program_address(seeds, &ID) == (self.address, bump),
            Fault::StaleMembership
        );
        Ok(())
    }
}

/// Physical identity is (market, address). Cross portfolios contribute separately
/// in each attached market. A vacant slot and a zero-cash live order differ.
#[derive(Debug, PartialEq, Eq)]
pub struct Projection {
    pub address: Address,
    pub market: u32,
    pub shard: u16,
    pub generation: u64,
    pub contribution: Item,
}

impl Projection {
    pub fn record(&self) -> Record {
        Record {
            address: self.address.to_bytes(),
            market: self.market,
            shard: self.shard,
            generation: self.generation,
            value: self.contribution,
        }
    }
}

pub struct Reader {
    domain: Address,
    layout: Layout,
}

impl Reader {
    pub fn new(domain: Address, market: u32, image: Image<'_>) -> Result<Self> {
        let layout: RiskLayout = image.decode()?;
        image.canonical(&[b"risk_layout", &market.to_le_bytes()], layout.bump)?;
        require!(
            layout.version == VERSION
                && layout.domain == domain
                && layout.market == market
                && layout.shards.is_power_of_two()
                && layout.shards <= rivalt_v03_core::obligations::MAX_SHARDS,
            Fault::RiskLayout
        );
        Ok(Self {
            domain,
            layout: Layout {
                market,
                shards: layout.shards,
            },
        })
    }

    pub fn layout(&self) -> Layout {
        self.layout
    }

    fn margin(&self, image: Image<'_>, mode: u8) -> Result<Margin> {
        let margin: Margin = image.decode()?;
        image.canonical(
            &[b"margin", margin.owner.as_ref(), &margin.id.to_le_bytes()],
            margin.bump,
        )?;
        require!(
            margin.version == VERSION
                && margin.domain == self.domain
                && margin.mode == mode
                && margin.home_shard == 0
                && margin.closed <= 1
                && margin.cash <= MAX_ATOMS
                && margin.reserved <= margin.cash,
            Fault::Mode
        );
        Ok(margin)
    }

    fn slot(
        &self,
        address: Address,
        slot: &Slot,
        fraction: u64,
        cross: bool,
    ) -> Result<Projection> {
        let market = self.layout.market;
        require!(
            slot.market == market && slot.generation > 0,
            Fault::StaleMembership
        );
        let contribution = Item::slot(SlotState {
            position: slot.financial()?,
            funded_fraction: fraction.into(),
            reserved_atoms: slot.reservations.into(),
            orders: slot.order_count(),
            cross,
        })
        .map_err(|_| Fault::Arithmetic)?;
        Ok(Projection {
            address,
            market,
            shard: position_shard(address, market, self.layout.shards)?,
            generation: slot.generation,
            contribution,
        })
    }

    pub fn isolated(&self, root: Image<'_>, image: Image<'_>) -> Result<Projection> {
        let margin = self.margin(root, 0)?;
        let p: Isolated = image.decode()?;
        image.canonical(
            &[
                b"iso",
                root.address.as_ref(),
                &self.layout.market.to_le_bytes(),
                &p.sub_id.to_le_bytes(),
            ],
            p.bump,
        )?;
        require!(
            p.version == VERSION
                && p.margin == root.address
                && p.closed <= 1
                && p.cash <= MAX_ATOMS
                && p.core.reservations <= p.cash,
            Fault::StaleMembership
        );
        // Retired roots may still have historical children on the chain.
        require!(margin.closed == 0 || p.closed == 1, Fault::Inactive);
        require!(
            p.closed == 0 || (p.core.clear() && p.fraction() == 0 && p.cash == 0),
            Fault::Obligation
        );
        self.slot(image.address, &p.core, p.fraction(), false)
    }

    pub fn cross(&self, image: Image<'_>) -> Result<Projection> {
        let m = self.margin(image, 1)?;
        require!(
            m.kind == 0
                && m.slots.len() <= CAPACITY
                && m.slots.windows(2).all(|v| v[0].market < v[1].market),
            Fault::IncompletePortfolio
        );
        require!(
            m.closed == 0
                || (m.cash == 0
                    && m.reserved == 0
                    && m.active_session() == 0
                    && m.slots.iter().all(Slot::clear)),
            Fault::Obligation
        );
        let slot = m
            .slots
            .iter()
            .find(|s| s.market == self.layout.market)
            .ok_or(Fault::IncompletePortfolio)?;
        // Shared collateral is never copied into a market's claim total.
        // Session holds are independent barriers checked at market level.
        self.slot(image.address, slot, 0, true)
    }

    pub fn receipt(&self, image: Image<'_>, progress: Image<'_>) -> Result<Projection> {
        let r: LiquidationReceipt = image.decode()?;
        let p: LiquidationSettlement = progress.decode()?;
        let k = r.origin;
        let market = self.layout.market;
        image.canonical(
            &[
                b"receipt",
                self.domain.as_ref(),
                k.source_page.as_ref(),
                &[k.offset],
                &k.incarnation.to_le_bytes(),
                &k.generation.to_le_bytes(),
            ],
            r.bump,
        )?;
        progress.canonical(&[b"receipt_settle", image.address.as_ref()], p.bump)?;
        let loc = Location {
            side: k.side,
            page: k.page_id,
            offset: k.offset,
        };
        require!(
            r.version == VERSION
                && p.version == VERSION
                && r.domain == self.domain
                && r.market == market
                && p.receipt == image.address
                && k.side <= 1
                && k.offset < 64
                && k.risk_shard < self.layout.shards
                && k.incarnation == 1
                && r.cell.generation == k.generation
                && r.cell.members > 0
                && k.source_page == loc.address(market, k.risk_shard).0,
            Fault::StaleMembership
        );
        require!(
            p.sequence > 0
                && p.remaining <= r.cell.members
                && p.paid_units >= 0
                && p.written_off_units >= 0
                && (p.remaining != 0 || p.signed_remaining == 0)
                && (!p.finalized || p.remaining == 0),
            Fault::Obligation
        );
        Ok(Projection {
            address: image.address,
            market,
            shard: k.risk_shard,
            generation: k.generation,
            contribution: if p.finalized {
                Item::EMPTY
            } else {
                Item::RECEIPT
            },
        })
    }
}
