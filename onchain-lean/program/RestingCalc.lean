import PackedRead

/-! Shared arithmetic for the two forms of durable order. The caller
supplies the applicable fault for a failed aggregate payment check. -/
namespace Program.RestingCalc
open LeanSVM

@[inline] def move (before previous held code : UInt64) : SolanaM UInt64 := do
  SolanaM.require (previous <= before) code
  let others := before - previous
  SolanaM.require (held <= 0xffffffffffffffff - others) code
  return others + held

@[inline] def count (before : UInt32) (opened closed : Bool) : SolanaM UInt64 := do
  let drop : UInt64 := if closed then 1 else 0
  let add : UInt64 := if opened then 1 else 0
  SolanaM.require (drop <= before.toUInt64) 6010
  let next := before.toUInt64 - drop + add
  SolanaM.require (next <= 0xffffffff) 6010
  return next

@[inline] def creation (sequence id : UInt64) : SolanaM Unit := do
  SolanaM.require (sequence > 0 && id >>> 6 == sequence && (id &&& 63) < 32) 6025

@[inline] def capacity (isolated creating : Bool) (before : UInt32) : SolanaM Unit := do
  SolanaM.require (!isolated || !creating || before < 32) 6011

/-- On an initialized order the denominator is at most MAX_LOTS.
Splitting off the quotient keeps the residual product in one word. -/
@[inline] def share (risk left placed : UInt64) : UInt64 :=
  let whole := risk / placed
  let rem := risk % placed
  whole * left + (rem * left + (placed - 1)) / placed

@[inline] def portion (placed risk remaining fee quantity charge : UInt64)
    (partialOK : Bool) : SolanaM UInt64 := do
  SolanaM.require (0 < quantity && quantity <= remaining && (partialOK || quantity == remaining)
    && remaining <= placed && 0 < charge && charge <= fee) 6025
  let left := remaining - quantity
  let next := share risk left placed
  let unspent := if left == 0 then 0 else fee - charge
  SolanaM.require (unspent <= 0xffffffffffffffff-next) 6025
  return next + unspent

@[inline] def nextRevision (actual expected : UInt64) : SolanaM UInt64 := do
  SolanaM.require (actual == expected && actual != 0xffffffffffffffff) 6025
  return actual + 1

/-- Reserve update after authenticating the current order. The caller
uses the checked revision and hold when committing the rest of the row. -/
@[inline] def release (rev expected risk fee total : UInt64) : SolanaM UInt64 := do
  let _ ← nextRevision rev expected
  SolanaM.require (fee <= 0xffffffffffffffff-risk) 6025
  move total (risk + fee) 0 6025

@[inline] def applyFill (generation current rev expected placed initial remaining risk fee
    quantity charge total : UInt64) (partialOK : Bool) : SolanaM UInt64 := do
  SolanaM.require (generation == current) 6025
  let others ← release rev expected risk fee total
  let next ← portion placed initial remaining fee quantity charge partialOK
  move others 0 next 6025

end Program.RestingCalc
