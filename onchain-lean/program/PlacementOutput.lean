import PlacementPosting

/-! Materialize the bounds of the two variable destinations for lowering.
The input-region guards supplement the row and vector length checks. -/
namespace Program.PlacementOutput
open LeanSVM

@[inline] def write (dst ix margin r signer id gen revision risk total : Ptr)
    (bump : UInt8) (packed : Bool) : SolanaM Unit := do
  let index := id &&& 15
  if packed then PlaceRow.mark dst index true
  let row ← inputAddr (if packed then dst+109+390*index else dst) 390
  let count := (← loadU32 ix 140).toUInt64
  SolanaM.require (count <= 3) 6025
  let tail ← inputAddr (row+201+count*44) 57
  let qty ← loadU64 ix 68
  let fee ← loadU64 ix 84
  if packed then memset row 0 390
  PlaceStore.header row margin (r+10) signer id bump
  PlaceStore.intent (row+114) ix count
  PlaceStore.balance tail gen revision qty risk fee
  RestingSignal.emit row tail total

end Program.PlacementOutput
