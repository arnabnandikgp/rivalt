import RestingCalc

/-! Durable intents use a 96-byte slot. Closing removes the live hold
and decrements the count. The backing check comes first as in
`resting::change_slot`. Both guards precede the account writes because
Rust updates a local slot copy before committing the reservation. -/
namespace Program.CancelSlot
open LeanSVM

@[noinline] def change (slot held : Ptr) : SolanaM Unit := do
  let before ← loadU64 slot 84
  let reserved ← RestingCalc.move before held 0 6013
  let orders ← loadU32 slot 92
  let count ← RestingCalc.count orders false true
  storeU64 slot 84 reserved
  storeU32 slot 92 count.toUInt32

end Program.CancelSlot
