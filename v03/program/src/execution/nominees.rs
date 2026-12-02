use super::*;
use anchor_lang::solana_program::{
    instruction::{AccountMeta, Instruction},
    program::{get_return_data, invoke},
};
use anchor_lang::{BorshConfig, BORSH_CONFIG};
use maker_interface::canonical::ExecutionCurve;
use rivalt_v03_maker::{Book, Price, Request, Response};
use solana_sha256_hasher::hash;

pub(super) struct Nominee {
    pub registration: MakerRegistration,
    pub lane: MakerLane,
    pub position: Isolated,
    pub record: ExecutionRecord,
    pub publication: Box<(Book, Price)>,
    pub lane_idx: usize,
    pub position_idx: usize,
    pub record_idx: usize,
    book_idx: usize,
    price_idx: usize,
    producer_idx: usize,
    pub row: [Row; 1],
}
impl Nominee {
    #[inline(never)]
    pub(super) fn load(
        a: &mut Accounts,
        ctx: &ExecuteMarket,
        id: u32,
        snapshot: Snapshot,
        cache: &mut Vec<(Address, Address, [u8; 32])>,
    ) -> Result<Box<Self>> {
        let mid = ctx.market.id.to_le_bytes();
        let reg_key = key(&[b"maker", &id.to_le_bytes()]);
        let r = a.lookup(reg_key, false, Fault::MakerBinding)?;
        let registration: MakerRegistration = a.read(r)?;
        require!(
            registration.version == VERSION
                && registration.id == id
                && registration.domain == *ctx.domain.address()
                && registration.margin
                    == key(&[b"margin", registration.owner.as_ref(), &id.to_le_bytes()]),
            Fault::MakerBinding
        );
        let producer_idx = a.lookup(registration.producer, false, Fault::MakerBinding)?;
        let data_idx = a.lookup(registration.program_data, false, Fault::MakerBinding)?;
        let digest = if let Some((_, data, d)) =
            cache.iter().find(|(p, _, _)| *p == registration.producer)
        {
            require!(*data == registration.program_data, Fault::MakerBinding);
            *d
        } else {
            let d = makers::code_digest(&a.views[producer_idx], &a.views[data_idx])?;
            cache.push((registration.producer, registration.program_data, d));
            d
        };
        require!(digest == registration.approved_hash, Fault::MakerUpgrade);
        let pos_key = key(&[
            b"iso",
            registration.margin.as_ref(),
            &mid,
            &0u16.to_le_bytes(),
        ]);
        let lane_idx = a.lookup(
            key(&[b"maker_cap", &id.to_le_bytes(), &mid, &0u16.to_le_bytes()]),
            true,
            Fault::MakerBinding,
        )?;
        let lane: MakerLane = a.read(lane_idx)?;
        require!(
            lane.version == VERSION
                && lane.registration == reg_key
                && lane.market == ctx.market.id
                && lane.position == pos_key
                && lane.reserved_base <= lane.base_limit,
            Fault::MakerBinding
        );
        let position_idx = a.lookup(pos_key, true, Fault::MakerBinding)?;
        let position: Isolated = a.read(position_idx)?;
        require!(
            position.version == VERSION
                && position.margin == registration.margin
                && position.sub_id == 0
                && position.core.market == ctx.market.id,
            Fault::MakerBinding
        );
        let record_idx = a.lookup(
            key(&[b"exec", pos_key.as_ref()]),
            true,
            Fault::StaleMembership,
        )?;
        let record: ExecutionRecord = a.read(record_idx)?;
        require!(
            record.version == VERSION && record.financial == pos_key,
            Fault::StaleMembership
        );
        old_membership(a, &ctx.layout, &record, &position)?;
        let book_idx = a.lookup(lane.book, false, Fault::MakerBinding)?;
        let price_idx = a.lookup(lane.price, false, Fault::MakerBinding)?;
        let publication = Box::new(makers::read_book(
            &registration,
            *ctx.market.address(),
            pos_key,
            &a.views[book_idx],
            &a.views[price_idx],
        )?);
        let row = [(ctx.market.id, position.core.financial()?, snapshot)];
        Ok(Box::new(Self {
            registration,
            lane,
            position,
            record,
            publication,
            lane_idx,
            position_idx,
            record_idx,
            book_idx,
            price_idx,
            producer_idx,
            row,
        }))
    }
    pub(super) fn participant<'a>(&'a self, restricted_markets: &'a [u32]) -> Participant<'a> {
        Participant {
            id: self.lane.position.to_bytes(),
            cash: self.position.cash,
            funded_fraction: self.position.fraction(),
            reserved: self.position.core.reservations,
            extra_risk_reservation: 0,
            base_limit: self.lane.base_limit - self.lane.reserved_base,
            restricted_markets,
            legs: &self.row,
        }
    }
    fn consumed(&self, buy: bool) -> u64 {
        if buy {
            self.lane.consumed_ask
        } else {
            self.lane.consumed_bid
        }
    }
    pub(super) fn offer(&self, now: Publication, buy: bool) -> selection::Book<'_> {
        let (book, price) = self.publication.as_ref();
        selection::Book {
            current: Candidate {
                id: self.registration.id,
                authority_epoch: self.registration.authority_epoch,
                control_epoch: book.structural_epoch,
                shape_epoch: book.structural_epoch,
                depth_epoch: self.lane.depth_epoch,
            },
            shape: &book.shape,
            anchor: price.anchor,
            consumed: self.consumed(buy),
            live: self.registration.active == 1
                && self.lane.active == 1
                && self.position.closed == 0
                && price.sequence > 0
                && price.structural_epoch == book.structural_epoch
                && (Publication {
                    slot: price.slot,
                    time: price.time,
                })
                .live(now, u64::from(book.shape.ttl_slots).min(800), 120),
        }
    }
    /// Only the two pre-validated read-only quote accounts are visible to the maker.
    pub(super) fn confirm(
        &self,
        a: &Accounts,
        market: Address,
        buy: bool,
        lots: u64,
        gross: u64,
    ) -> Result<()> {
        let (book, price) = self.publication.as_ref();
        let request = Request {
            version: rivalt_v03_maker::VERSION,
            domain: self.registration.domain,
            market,
            capital: self.lane.position,
            id: self.registration.id,
            structural_epoch: book.structural_epoch,
            side: u8::from(!buy),
            lots,
            inventory: self.position.core.q,
            consumed: self.consumed(buy),
        };
        let (expected, remaining) = ExecutionCurve::new_with_ttl(
            &book.shape,
            price.anchor,
            request.side,
            request.inventory,
            request.consumed,
            800,
        )
        .and_then(|c| c.quote(lots))
        .map_err(|_| Fault::QuoteUnavailable)?;
        require!(expected == gross, Fault::MakerBinding);
        let mut data = hash(b"global:quote").to_bytes()[..8].to_vec();
        <Request as SchemaWrite<BorshConfig>>::write(&mut data, &request)
            .map_err(|_| Fault::MakerBinding)?;
        let b = &a.views[self.book_idx];
        let p = &a.views[self.price_idx];
        let producer = &a.views[self.producer_idx];
        invoke(
            &Instruction {
                program_id: self.registration.producer,
                accounts: vec![
                    AccountMeta::new_readonly(*b.address(), false),
                    AccountMeta::new_readonly(*p.address(), false),
                ],
                data,
            },
            &[
                b.to_cpi_handle(),
                p.to_cpi_handle(),
                producer.to_cpi_handle(),
            ],
        )?;
        let (returned, bytes) = get_return_data().ok_or(Fault::MakerBinding)?;
        require!(returned == self.registration.producer, Fault::MakerBinding);
        let actual: Response = anchor_lang::wincode::config::deserialize(&bytes, BORSH_CONFIG)
            .map_err(|_| Fault::MakerBinding)?;
        require!(
            actual.request == request
                && actual.gross == gross
                && actual.remaining == remaining
                && actual.sequence == price.sequence
                && actual.anchor == price.anchor,
            Fault::MakerBinding
        );
        Ok(())
    }
    pub(super) fn commit(
        &mut self,
        a: &mut Accounts,
        fill: Fill,
        buy: bool,
        lots: u64,
        location: Option<(Location, u64)>,
    ) -> Result<()> {
        self.position.core.apply(fill.position)?;
        self.position.cash = fill.cash;
        self.record.set_location(location);
        advance(&mut self.record.sequence)?;
        let consumed = if buy {
            &mut self.lane.consumed_ask
        } else {
            &mut self.lane.consumed_bid
        };
        *consumed = consumed.checked_add(lots).ok_or(Fault::Arithmetic)?;
        advance(&mut self.lane.sequence)?;
        a.write(self.record_idx, &self.record)?;
        a.write(self.position_idx, &self.position)?;
        a.write(self.lane_idx, &self.lane)
    }
}
