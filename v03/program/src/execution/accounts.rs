use super::*;
use anchor_lang::{AccountDeserialize, BorshConfig};

/// Resolve remaining accounts by canonical address. Shared accounts may satisfy several logical reads.
pub(super) struct Accounts {
    pub views: Vec<AccountView>,
    used: u64,
}
impl Accounts {
    pub fn new(views: Vec<AccountView>) -> Result<Self> {
        require!(views.len() <= 64, Fault::Capacity);
        for (i, v) in views.iter().enumerate() {
            require!(
                !views[..i].iter().any(|a| a.address() == v.address()),
                Fault::Alias
            );
        }
        Ok(Self { views, used: 0 })
    }
    pub fn lookup(&mut self, key: Address, writable: bool, missing: Fault) -> Result<usize> {
        let index = self.witness(key, missing)?;
        require!(
            self.views[index].is_writable() == writable,
            Fault::ExtraAccount
        );
        Ok(index)
    }
    // Solana unions account privileges across instructions. A canonical read-only witness may
    // also be writable to another instruction in an atomic record-and-collect transaction.
    pub fn witness(&mut self, key: Address, missing: Fault) -> Result<usize> {
        let index = self
            .views
            .iter()
            .position(|a| *a.address() == key)
            .ok_or(missing)?;
        self.used |= 1u64 << index;
        Ok(index)
    }
    pub fn read<T: AccountDeserialize + Space>(&self, id: usize) -> Result<T> {
        let v = &self.views[id];
        require!(v.owner() == &ID && !v.executable(), Fault::Version);
        let bytes = v.try_borrow()?;
        require!(bytes.len() == 8 + T::INIT_SPACE, Fault::Version);
        T::try_deserialize(&mut &bytes[..]).map_err(|_| Fault::Version.into())
    }
    pub fn write<T: SchemaWrite<BorshConfig, Src = T> + Space + Discriminator>(
        &mut self,
        id: usize,
        value: &T,
    ) -> Result<()> {
        let v = &mut self.views[id];
        require!(
            v.is_writable() && v.owner() == &ID && !v.executable(),
            Fault::Version
        );
        let mut bytes = v.try_borrow_mut()?;
        require!(bytes.len() == 8 + T::INIT_SPACE, Fault::Version);
        require!(bytes[..8] == *T::DISCRIMINATOR, Fault::Version);
        T::write(&mut bytes[8..], value).map_err(|_| Fault::Version.into())
    }
    pub fn finish(&self) -> Result<()> {
        require!(
            self.used.count_ones() as usize == self.views.len(),
            Fault::ExtraAccount
        );
        Ok(())
    }

    pub fn snapshot(
        &mut self,
        domain_id: u16,
        domain: Address,
        market: u32,
        now: Publication,
    ) -> Result<Snapshot> {
        let (snapshot, restricted) = self.policy_snapshot(domain_id, domain, market, now)?;
        require!(!restricted, Fault::DefaultRestricted);
        Ok(snapshot)
    }

    pub fn policy_snapshot(
        &mut self,
        domain_id: u16,
        domain: Address,
        market: u32,
        now: Publication,
    ) -> Result<(Snapshot, bool)> {
        let (snapshot, policy) = self.cross_policy_input(domain_id, domain, market, now, false)?;
        Ok((
            snapshot,
            policy.status != rivalt_v03_core::default::SettlementStatus::Normal,
        ))
    }
    pub(super) fn cross_policy_input(
        &mut self,
        domain_id: u16,
        domain: Address,
        market: u32,
        now: Publication,
        writable_risk: bool,
    ) -> Result<(Snapshot, rivalt_v03_core::default::MarketPolicy)> {
        use rivalt_v03_core::default::{MarketPolicy, SettlementStatus};
        let id = market.to_le_bytes();
        let market_key = key(&[b"market", &id]);
        let si = self.lookup(key(&[b"mstate", &id]), false, Fault::IncompletePortfolio)?;
        let risk_key = key(&[b"risk_snap", &domain_id.to_le_bytes(), &id]);
        let ri = if writable_risk {
            self.witness(risk_key, Fault::IncompletePortfolio)?
        } else {
            self.lookup(risk_key, false, Fault::IncompletePortfolio)?
        };
        let state: MarketState = self.read(si)?;
        let risk: MarketRiskEntry = self.read(ri)?;
        require!(
            state.version == VERSION
                && state.market == market_key
                && risk.domain == domain
                && risk.market == market_key
                && risk.market_id == market,
            Fault::IncompletePortfolio
        );
        Ok((
            risk.current_snapshot(now, state.revision)?,
            MarketPolicy {
                market,
                status: if risk.settlement_status == 0 {
                    SettlementStatus::Normal
                } else {
                    SettlementStatus::Pending
                },
                epoch: risk.default_epoch,
                revision: risk.risk_policy_version,
            },
        ))
    }

    pub fn page(&mut self, market: u32, shard: u16, l: Location) -> Result<usize> {
        self.lookup(l.address(market, shard).0, true, Fault::MissingPreparedPage)
    }
    pub fn validate_extra_pages(&self, layout: &RiskLayout, shards: &[u16]) -> Result<()> {
        for (i, v) in self.views.iter().enumerate() {
            if self.used & (1u64 << i) != 0 {
                continue;
            }
            require!(
                v.owner() == &ID && v.is_writable() && !v.executable(),
                Fault::ExtraAccount
            );
            let bytes = v.try_borrow()?;
            require!(
                bytes.len() == 8 + RiskTickPage::INIT_SPACE + ticks::PAGE_DATA_BYTES,
                Fault::ExtraAccount
            );
            let page =
                RiskTickPage::try_deserialize(&mut &bytes[..]).map_err(|_| Fault::ExtraAccount)?;
            let (key, bump) = (Location {
                side: page.side,
                page: page.page_id,
                offset: 0,
            })
            .address(layout.market, page.shard);
            require!(
                page.version == VERSION
                    && page.incarnation == 1
                    && page.market == layout.market
                    && page.side <= 1
                    && shards.contains(&page.shard)
                    && page.bump == bump
                    && v.address() == &key,
                Fault::ExtraAccount
            );
        }
        Ok(())
    }
}
pub(super) fn key(seeds: &[&[u8]]) -> Address {
    find_program_address(seeds, &ID).0
}
