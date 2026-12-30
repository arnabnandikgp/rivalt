import PackedPick

/-! Remove the current hold exactly once before recomputing funded admission.
The caller has already checked the revision and loaded the position. -/
namespace Program.PlaceReplace
open LeanSVM

@[noinline] def available (tail expected current reserved : Ptr) : SolanaM Ptr := do
  let generation ← loadU64 tail 0
  let revision ← loadU64 tail 8
  SolanaM.require (revision == expected) 6025
  let prior ← PackedRead.amount tail
  SolanaM.require (generation == current && current != 0 &&
    revision != 0xffffffffffffffff) 6012
  RestingCalc.move reserved prior 0 6012

end Program.PlaceReplace
