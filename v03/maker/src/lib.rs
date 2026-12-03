//! Maker-owned publications. A quote can read only its book and price.
use anchor_lang::prelude::*;
use maker_interface::canonical::{ExecutionCurve, LiquidityShape};

#[cfg(not(feature = "maker-b"))]
declare_id!("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU");
#[cfg(feature = "maker-b")]
declare_id!("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe");
const CLEARING: Address = Address::from_str_const("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const MAX_SLOTS: u16 = 800;
const MAX_SECONDS: i64 = 120;
pub const VERSION: u8 = 1;
macro_rules! local {
    ($ctx:expr) => {
        require!(
            cfg!(feature = "local-pricing") && $ctx.remaining_accounts()?.is_empty(),
            Fault::Profile
        )
    };
}

#[account(borsh)]
#[derive(InitSpace)]
pub struct Book {
    pub version: u8,
    pub bump: u8,
    pub owner: Address,
    pub domain: Address,
    pub market: Address,
    pub capital: Address,
    pub id: u32,
    pub updater: Address,
    pub expiry_slot: u64,
    pub structural_epoch: u64,
    pub shape: LiquidityShape,
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct Price {
    pub version: u8,
    pub bump: u8,
    pub book: Address,
    pub structural_epoch: u64,
    pub sequence: u64,
    /// Whole quote atoms per base lot. A canonical quote returns total whole atoms.
    pub anchor: u64,
    pub slot: u64,
    pub time: i64,
}
#[derive(AnchorSerialize, AnchorDeserialize, Clone, PartialEq, Eq, IdlType)]
pub struct Request {
    pub version: u8,
    pub domain: Address,
    pub market: Address,
    pub capital: Address,
    pub id: u32,
    pub structural_epoch: u64,
    pub side: u8,
    pub lots: u64,
    pub inventory: i64,
    pub consumed: u64,
}
#[derive(AnchorSerialize, AnchorDeserialize, Clone, IdlType)]
pub struct Response {
    pub request: Request,
    pub sequence: u64,
    pub gross: u64,
    pub remaining: u64,
    pub anchor: u64,
}
#[derive(Accounts)]
#[instruction(capital:Address)]
pub struct CreateBook {
    #[account(mut)]
    pub owner: Signer,
    #[account(init,payer=owner,space=8+Book::INIT_SPACE,seeds=[b"book",owner.address().as_ref(),capital.as_ref()],bump)]
    pub book: Box<BorshAccount<Book>>,
    #[account(init,payer=owner,space=8+Price::INIT_SPACE,seeds=[b"price",book.address().as_ref()],bump)]
    pub price: BorshAccount<Price>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct Publish {
    pub actor: Signer,
    #[account(seeds=[b"book",book.owner.as_ref(),book.capital.as_ref()],bump=book.bump,constraint=book.version==VERSION @ Fault::Identity)]
    pub book: Box<BorshAccount<Book>>,
    #[account(mut,seeds=[b"price",book.address().as_ref()],bump=price.bump,has_one=book,constraint=price.version==VERSION @ Fault::Identity)]
    pub price: BorshAccount<Price>,
}
#[derive(Accounts)]
pub struct Manage {
    pub owner: Signer,
    #[account(seeds=[b"maker_ctrl",book.capital.as_ref()],bump,seeds::program=CLEARING)]
    pub controller: Signer,
    #[account(mut,seeds=[b"book",owner.address().as_ref(),book.capital.as_ref()],bump=book.bump,has_one=owner,constraint=book.version==VERSION @ Fault::Identity)]
    pub book: Box<BorshAccount<Book>>,
}
#[derive(Accounts)]
pub struct ReadQuote {
    #[account(seeds=[b"book",book.owner.as_ref(),book.capital.as_ref()],bump=book.bump,constraint=book.version==VERSION @ Fault::Identity)]
    pub book: Box<BorshAccount<Book>>,
    #[account(seeds=[b"price",book.address().as_ref()],bump=price.bump,has_one=book,constraint=price.version==VERSION @ Fault::Identity)]
    pub price: BorshAccount<Price>,
}
fn validate_updater(key: Address, expiry: u64, now: u64) -> Result<()> {
    require!(
        (key == Address::default() && expiry == 0) || (key != Address::default() && expiry > now),
        Fault::Authority
    );
    Ok(())
}
#[cfg(not(feature = "state-only"))]
#[program]
pub mod rivalt_v03_maker {
    use super::*;
    pub fn create_book(
        ctx: &mut Context<CreateBook>,
        capital: Address,
        domain: Address,
        market: Address,
        id: u32,
        shape: LiquidityShape,
        updater: Address,
        expiry: u64,
    ) -> Result<()> {
        local!(ctx);
        require!(
            capital != Address::default()
                && market != Address::default()
                && domain != Address::default(),
            Fault::Identity
        );
        shape
            .validate_with_ttl(MAX_SLOTS)
            .map_err(|_| Fault::Quote)?;
        validate_updater(updater, expiry, Clock::get()?.slot)?;
        let book = &mut ctx.accounts.book;
        book.version = VERSION;
        book.bump = ctx.bumps.book;
        book.owner = *ctx.accounts.owner.address();
        book.capital = capital;
        book.domain = domain;
        book.market = market;
        book.id = id;
        book.updater = updater;
        book.expiry_slot = expiry;
        book.structural_epoch = 1;
        book.shape = shape;
        let price = &mut ctx.accounts.price;
        price.version = VERSION;
        price.bump = ctx.bumps.price;
        price.book = *book.address();
        emit!(configuration(book));
        Ok(())
    }
    pub fn publish(
        ctx: &mut Context<Publish>,
        expected_epoch: u64,
        expected_sequence: u64,
        anchor: u64,
    ) -> Result<()> {
        local!(ctx);
        let b = &ctx.accounts.book;
        let p = &mut ctx.accounts.price;
        let now = Clock::get()?;
        let actor = *ctx.accounts.actor.address();
        require!(
            actor == b.owner || (actor == b.updater && now.slot < b.expiry_slot),
            Fault::Authority
        );
        require!(
            b.structural_epoch == expected_epoch && p.sequence == expected_sequence,
            Fault::Stale
        );
        require!(
            now.unix_timestamp >= 0 && (1..=1_000_000).contains(&anchor),
            Fault::Quote
        );
        p.anchor = anchor;
        p.sequence = p.sequence.checked_add(1).ok_or(Fault::Stale)?;
        p.structural_epoch = b.structural_epoch;
        p.slot = now.slot;
        p.time = now.unix_timestamp;
        emit!(PricePublished {
            version: VERSION,
            book: *b.address(),
            structural_epoch: p.structural_epoch,
            sequence: p.sequence,
            anchor,
            slot: p.slot,
            time: p.time
        });
        Ok(())
    }
    pub fn manage(
        ctx: &mut Context<Manage>,
        expected_epoch: u64,
        shape: LiquidityShape,
        updater: Address,
        expiry: u64,
    ) -> Result<()> {
        local!(ctx);
        let b = &mut ctx.accounts.book;
        require!(expected_epoch == b.structural_epoch, Fault::Stale);
        shape
            .validate_with_ttl(MAX_SLOTS)
            .map_err(|_| Fault::Quote)?;
        validate_updater(updater, expiry, Clock::get()?.slot)?;
        b.structural_epoch = b.structural_epoch.checked_add(1).ok_or(Fault::Stale)?;
        b.shape = shape;
        b.updater = updater;
        b.expiry_slot = expiry;
        emit!(configuration(b));
        Ok(())
    }
    pub fn quote(ctx: &mut Context<ReadQuote>, request: Request) -> Result<Response> {
        local!(ctx);
        let b = &ctx.accounts.book;
        let p = &ctx.accounts.price;
        let clock = Clock::get()?;
        require!(
            request.version == VERSION
                && request.domain == b.domain
                && request.market == b.market
                && request.capital == b.capital
                && request.id == b.id,
            Fault::Identity
        );
        require!(
            p.sequence > 0
                && request.structural_epoch == b.structural_epoch
                && p.structural_epoch == b.structural_epoch,
            Fault::Stale
        );
        require!(
            clock
                .slot
                .checked_sub(p.slot)
                .is_some_and(|v| v <= u64::from(b.shape.ttl_slots))
                && clock
                    .unix_timestamp
                    .checked_sub(p.time)
                    .is_some_and(|v| (0..=MAX_SECONDS).contains(&v)),
            Fault::Stale
        );
        let curve = ExecutionCurve::new_with_ttl(
            &b.shape,
            p.anchor,
            request.side,
            request.inventory,
            request.consumed,
            MAX_SLOTS,
        )
        .map_err(|_| Fault::Quote)?;
        let (gross, remaining) = curve.quote(request.lots).map_err(|_| Fault::Quote)?;
        Ok(Response {
            request,
            sequence: p.sequence,
            gross,
            remaining,
            anchor: p.anchor,
        })
    }
}
#[event]
pub struct PricePublished {
    pub version: u8,
    pub book: Address,
    pub structural_epoch: u64,
    pub sequence: u64,
    pub anchor: u64,
    pub slot: u64,
    pub time: i64,
}
#[event]
pub struct BookConfigured {
    pub version: u8,
    pub book: Address,
    pub domain: Address,
    pub market: Address,
    pub capital: Address,
    pub owner: Address,
    pub structural_epoch: u64,
    pub updater: Address,
    pub expiry_slot: u64,
    pub shape: LiquidityShape,
}

fn configuration(book: &BorshAccount<Book>) -> BookConfigured {
    BookConfigured {
        version: VERSION,
        book: *book.address(),
        domain: book.domain,
        market: book.market,
        capital: book.capital,
        owner: book.owner,
        structural_epoch: book.structural_epoch,
        updater: book.updater,
        expiry_slot: book.expiry_slot,
        shape: book.shape.clone(),
    }
}

#[error_code]
pub enum Fault {
    Profile,
    Identity,
    Authority,
    Stale,
    Quote,
}
