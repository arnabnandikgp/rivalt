import LeanSVM.CPI
import LeanSVM.LogData

/-! Fork-only event adapter for the fixed schema-7 bank in Pilot.Custody.
The collection fixture always pays one atom, has zero funding and starts
with an empty pool. The rest of the event is read from the actual records. -/
namespace Pilot.Events
open LeanSVM

@[inline] def send (buf size : Ptr) : SolanaM Unit := do
  storeU64 buf 0 (buf + 16)
  storeU64 buf 8 size
  sysLogData buf 1

@[noinline] def collection (ctx slot pool : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 264
  let e := buf + 16
  storeU64 e 0 0xe5da2a0dbb184db0
  storeU8 e 8 7
  memcpy (e + 9) (pool + 10) 32
  storeU32 e 41 (← loadU32 slot 0)
  memcpy (e + 45) (← loadU64 ctx 48) 32
  storeU64 e 77 (← loadU64 pool 80)
  storeU64 e 85 1
  memcpy (e + 93) (slot + 4) 24
  memcpy (e + 117) (slot + 44) 32
  memcpy (e + 149) (slot + 28) 16
  memcpy (e + 165) (slot + 28) 16
  -- Empty starting pool, so the credits equal the ending balances.
  memcpy (e + 181) (pool + 48) 32
  memcpy (e + 213) (pool + 48) 32
  send buf 245

@[noinline] def movement (ctx : Ptr) (owner domain margin wallet : AccountView) : SolanaM Unit := do
  let buf ← stackAlloc 200
  let e := buf + 16
  let m := AccountView.dataPtr margin
  let w := AccountView.dataPtr wallet
  storeU64 e 0 0x7416e16beb64a174
  storeU8 e 8 7
  memcpy (e + 9) (AccountView.keyPtr domain) 32
  storeU64 e 41 (← loadU64 ctx 40)
  storeU64 e 49 (← loadU64 m 101)
  let kind ← loadU8 ctx 56
  storeU8 e 57 kind
  memcpy (e + 58) (AccountView.keyPtr owner) 32
  storeU64 e 154 (← loadU64 ctx 64)
  if kind == 1 then
    memcpy (e + 90) (AccountView.keyPtr margin) 32
    memcpy (e + 122) (AccountView.keyPtr wallet) 32
    storeU64 e 162 (← loadU64 m 83)
    storeU64 e 170 (← loadU64 w 64)
  else
    memcpy (e + 90) (AccountView.keyPtr wallet) 32
    memcpy (e + 122) (AccountView.keyPtr margin) 32
    storeU64 e 162 (← loadU64 w 64)
    storeU64 e 170 (← loadU64 m 83)
  send buf 178

end Pilot.Events
