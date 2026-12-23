// Additional isolated bank only. Proof for clean one-lot shorts in one cell.
// No member identity is trusted to an off-chain enumerator.
fn entry(p: Position) -> Option<i128> {
    (p.q == -1 && p.trading == 0 && p.funding == 0 && p.checkpoint == 0 && p.basis % SCALE == 0)
        .then_some(-p.basis)
}
fn band_post(counter: &mut FeeCounter, old: Position, next: Position) -> Result<()> {
    let (x, y) = (entry(old), entry(next));
    counter.shorts = counter
        .shorts
        .checked_add(delta(x.is_some(), y.is_some()))
        .ok_or(Fault::Arithmetic)?;
    counter.prices = counter
        .prices
        .checked_add(y.unwrap_or(0) - x.unwrap_or(0))
        .ok_or(Fault::Arithmetic)?;
    if let Some(p) = y {
        if counter.low == 0 || counter.low > p {
            counter.low = p;
        }
        counter.high = counter.high.max(p);
        counter.step = gcd(counter.step, p);
    }
    Ok(())
}

#[derive(Default)]
struct Band {
    rows: i64,
    prices: i128,
    low: i128,
    high: i128,
    step: i128,
}
impl Band {
    fn merge(&mut self, c: &FeeCounter) -> Result<()> {
        self.rows = self.rows.checked_add(c.shorts).ok_or(Fault::Arithmetic)?;
        self.prices = self.prices.checked_add(c.prices).ok_or(Fault::Arithmetic)?;
        if c.low > 0 && (self.low == 0 || self.low > c.low) {
            self.low = c.low;
        }
        self.high = self.high.max(c.high);
        self.step = gcd(self.step, c.step);
        Ok(())
    }
}

#[inline(never)]
fn rebase(
    a: &TakePositions,
    accounts: &mut Accounts,
    cut: &Cut,
    receipt: &mut DefaultCase,
    snap: Snapshot,
    divisor: i128,
) -> Result<()> {
    let band = &cut.band;
    let loc = Location {
        side: 1,
        page: 0,
        offset: 0,
    };
    let page = accounts.page(a.market.id, 0, loc)?;
    let (_, cell) = ticks::read_cell(&accounts.views[page], &a.layout, 0, loc)?;
    let n = i128::from(band.rows);
    let cash = i128::try_from(cell.cash).map_err(|_| Fault::Arithmetic)?;
    let width = i128::from(a.layout.tick_width) * rivalt_v03_core::PRICE_QUANTUM;
    require!(
        i64::from(cell.members) == band.rows
            && cell.q == -n
            && cell.w.checked_add(cash) == Some(-band.prices)
            && band.high.checked_add(cash).ok_or(Fault::Arithmetic)? < width
            && band.step > 0
            && band.step % divisor == 0
            && snap.price % divisor == 0,
        Fault::Obligation
    );
    let minimum =
        exact(receipt.face, receipt.budget, band.low - snap.price).ok_or(Fault::Obligation)?;
    require!(
        minimum * 10000 > snap.maintenance_bps * snap.price,
        Fault::NotLiquidatable
    );
    receipt.band_generation = cell.generation;
    let loss = receipt.face - receipt.budget;
    ticks::adjust_band(&mut accounts.views[page], &a.layout, loc, cell, loss)
}

// Read the immutable terms and old membership. Rewriting a member's stored
// coefficients has no second effect on Q,W,cash or on settlement resources.
#[inline(never)]
pub(super) fn project(accounts: &mut Accounts, c: &mut ManageClaim) -> Result<()> {
    let k = key(&[
        b"default_case",
        c.ledger.domain.as_ref(),
        &c.market.id.to_le_bytes(),
        &1u64.to_le_bytes(),
    ]);
    let ev = accounts.witness(k, Fault::DefaultEpoch)?;
    let receipt: DefaultCase = accounts.read(ev)?;
    let r = &mut c.record;
    let idx = accounts.lookup(r.financial, true, Fault::Backing)?;
    let mut ip: Isolated = accounts.read(idx)?;
    require!(
        receipt.version == VERSION
            && receipt.domain == c.ledger.domain
            && receipt.market == c.market.id
            && receipt.epoch == 1
            && receipt.budget > 0
            && receipt.band_generation > 0
            && r.cohort_generation == receipt.band_generation
            && r.market == c.market.id
            && r.shard == 0
            && ip.closed == 0
            && ip.version == VERSION
            && ip.core.market == c.market.id
            && ip.margin == *c.margin.address()
            && !ip.historical
            && !ip.core.has_orders()
            && r.financial
                == key(&[
                    b"iso",
                    ip.margin.as_ref(),
                    &c.market.id.to_le_bytes(),
                    &ip.sub_id.to_le_bytes()
                ]),
        Fault::StaleMembership
    );
    let mut p = ip.core.financial()?;
    require!(
        r.checked_old(contribution(p, ip.cash, ip.fraction())?, &c.layout)?
            == Some(Location {
                side: 1,
                page: 0,
                offset: 0
            }),
        Fault::StaleMembership
    );
    let raw = entry(p).ok_or(Fault::Backing)? - receipt.seal_price;
    let award = exact(receipt.face, receipt.budget, raw).ok_or(Fault::Backing)?;
    p.basis = -receipt.seal_price;
    p.trading = award;
    ip.historical = true;
    ip.reserved_face = raw;
    ip.locked_units = award;
    ip.credit_epoch = 1;
    ip.core.apply_proven(p)?;
    advance(&mut r.cohort_generation)?;
    advance(&mut r.sequence)?;
    old_membership(accounts, &c.layout, r, &ip)?;
    accounts.finish()?;
    accounts.write(idx, &ip)
}
