//! Bounded, read-only maker quote contract. Quotes confer no clearing authority.
pub mod binding;
pub mod canonical;
pub mod routing;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum QuoteError {
    Binding,
    Lifetime,
    Bounds,
    Capacity,
    Arithmetic,
    Producer,
    Response,
    SearchLimit,
}
type QuoteResult<T> = core::result::Result<T, QuoteError>;
