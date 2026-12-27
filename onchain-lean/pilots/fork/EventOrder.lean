import Pilot.Events

/-! Two pre-encoded fields in input memory. Exercise the exact sender, order,
payload lengths and allocation sizes of the schema-7 fixture independently of
the custody transition that supplies the bytes. -/
namespace Pilot.EventOrder
open LeanSVM

@[noinline] def collection (src : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 264
  memcpy (buf + 16) src 245
  Events.send buf 245

@[noinline] def movement (src : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 200
  memcpy (buf + 16) src 178
  Events.send buf 178

def entry (input : Ptr) : SolanaM Unit := do
  collection input
  movement (input + 245)

end Pilot.EventOrder
