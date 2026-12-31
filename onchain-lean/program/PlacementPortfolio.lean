import PlacementTotals

/-! On validated rows, accumulate the other markets and visit the
order's own market last. The shared price accumulator still contains
only the other markets when the projected margin is computed. -/
namespace Program.PlacementPortfolio
open LeanSVM

@[inline] def size (q : Ptr) : Ptr := if q >= 0x8000000000000000 then 0-q else q

@[inline] def projected (n lots : Ptr) (short buy : Bool) : Ptr :=
  if short == buy then
    if n < lots then lots-n else n-lots
  else n+lots

@[noinline] def sibling (p slot snapshot : Ptr) : SolanaM Unit := do
  let q ← loadU64 slot 4
  let price ← loadU64 snapshot 135
  let rate := (← loadU16 snapshot 177).toUInt64
  PlacementTotals.append p slot snapshot (size q) price rate (q >= 0x8000000000000000)

@[inline] def selected (p slot snapshot n price rate lots limit fraction : Ptr)
    (short buy : Bool) : SolanaM Unit := do
  PlacementTotals.update p (projected n lots short buy) price rate
  PlacementTotals.append p slot snapshot n price rate short
  PlacementTotals.finish p lots price limit fraction buy

@[inline] def quote (p slot snapshot cash fraction prior fee lots limit : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  let q ← loadU64 slot 4
  let price ← loadU64 snapshot 135
  let rate := (← loadU16 snapshot 177).toUInt64
  selected p slot snapshot (size q) price rate lots limit fraction
    (q >= 0x8000000000000000) buy
  PlacementBudget.reserve p cash prior fee restricted reduce

end Program.PlacementPortfolio
