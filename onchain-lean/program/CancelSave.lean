import CancelFunds
import RestingSignal

namespace Program.CancelSave
open LeanSVM

/-- The packed serializer zeroes the unused bytes in a row. Individual
accounts preserve their unused suffix. The caller supplies a validated
row and the address of its 57-byte balance segment. -/
@[inline] def pad (row tail : Ptr) (packed : Bool) : SolanaM Unit := do
  let start := tail+57
  let size := row+390-start
  if packed && size != 0 then
    SolanaM.require (size <= 390) 6025
    -- Make the maximum fill width explicit for the compiler.
    memset start 0 (size &&& 511)

@[noinline] def save (row tail revision : Ptr) (expired packed : Bool) : SolanaM Unit := do
  CancelFunds.close tail revision expired
  pad row tail packed

@[noinline] def signal (row tail revision total : Ptr) (expired packed : Bool) : SolanaM Unit := do
  save row tail revision expired packed
  RestingSignal.emit row tail total

end Program.CancelSave
