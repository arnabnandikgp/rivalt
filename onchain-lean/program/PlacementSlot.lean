import PlacementExtras

/-! Apply a placement to the selected 96-byte slot. The capacity and
aggregate checks precede both stores. The market, financial position and
generation occupy the first 84 bytes and are never rewritten here. -/
namespace Program.PlacementSlot
open LeanSVM

@[noinline] def change (slot previous held total : Ptr) (isolated opening : Bool) :
    SolanaM Unit := do
  let orders ← loadU32 slot 92
  RestingCalc.capacity isolated opening orders
  let before ← loadU64 slot 84
  let reserved ← RestingCalc.move before previous held 6013
  let count ← RestingCalc.count orders opening false
  if isolated then SolanaM.require (reserved == total) 6013
  storeU64 slot 84 reserved
  storeU32 slot 92 count.toUInt32

end Program.PlacementSlot
