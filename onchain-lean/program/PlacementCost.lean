import PlacementPosting
import Collect

/-! Pricing a single flat market, with zero trading and funding claims.
The scratch region is 16 bytes. The two ceilings use different divisors.
The common funded test can run only after the quote components are known. -/
namespace Program.PlacementCost
open LeanSVM

@[inline] def gap (mark limit : Ptr) (buy : Bool) : Ptr :=
  if buy then (if mark < limit then limit-mark else 0)
  else if limit < mark then mark-limit else 0

@[noinline] def cost (scratch qty mark limit rate : Ptr) (buy : Bool) : SolanaM Ptr := do
  Wide.product scratch qty mark
  Wide.times scratch scratch rate
  let initial ← Collect.ceiling scratch 10000000000
  Wide.product scratch qty (gap mark limit buy)
  let loss ← Collect.ceiling scratch 1000000
  return initial+loss

@[noinline] def fund (cash prior risk fee : Ptr) : SolanaM Ptr := do
  SolanaM.require (cash <= 1000000000000000 && prior <= cash && fee > 0 &&
    fee <= cash-prior && risk <= cash-prior-fee) 6012
  return prior+risk+fee

@[noinline] def flat (scratch ix snapshot cash prior : Ptr) : SolanaM Ptr := do
  let qty ← loadU64 ix 68
  let limit ← loadU64 ix 11
  let fee ← loadU64 ix 84
  let mark ← loadU64 snapshot 135
  let rate := (← loadU16 snapshot 177).toUInt64
  SolanaM.require (qty > 0 && qty <= 100000000 && limit > 0 && limit <= 1000000000000000 &&
    (← loadU64 ix 108) != 0 && (← loadU8 ix 10) == 0 && (← loadU8 snapshot 213) == 0) 6012
  let risk ← cost scratch qty mark limit rate ((← loadU8 ix 67) == 1)
  fund cash prior risk fee

end Program.PlacementCost
