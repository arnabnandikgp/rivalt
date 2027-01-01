import CohortCloseAccounts

namespace Program.CohortCloseEmit
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open ReceiptFinalWords.Pair (load units)

@[noinline] def takeover (receipt pool : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 392
  let e := buf+16
  let r := dataPtr receipt
  seed buf 0 e 373
  storeU64 e 0 0x4ab0497a47c05fd6
  storeU8 e 8 7
  memcpy (e+9) (r+10) 36
  memcpy (e+45) (keyPtr receipt) 32
  memcpy (e+77) (r+46) 60
  storeU64 e 137 ((← loadU64 r 218)+1)
  memcpy (e+145) (r+106) 32
  memcpy (e+177) (r+226) 16
  memcpy (e+193) (r+214) 4
  memcpy (e+197) (r+258) 24
  memcpy (e+221) (r+154) 32
  memcpy (e+253) (r+338) 16
  memcpy (e+269) (r+306) 32
  memcpy (e+301) (r+298) 8
  memcpy (e+309) (pool+48) 16
  let cash ← load r 258
  let gross := units (← loadU64 r 298)
  cash.store e 325
  (cash.add gross).store e 341
  gross.store e 357
  sysLogData buf 1

@[noinline] def detail (dst src : Ptr) : SolanaM Unit := do
  if (← loadU8 src 0) == 1 then memcpy dst src 75
  else storeU8 dst 0 0

@[noinline] def arrival (dst src ex : Ptr) : SolanaM Unit := do
  if (← loadU8 src 0) == 1 then
    memcpy dst src 19
    storeU64 dst 19 (← loadU64 ex 100)
    memcpy (dst+27) (src+27) 48
  else storeU8 dst 0 0

@[noinline] def movement (ctx ex : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 256
  let e := buf+16
  let old := ctx+240
  let dest := ctx+328
  let a : Ptr := if (← loadU8 old 0) == 1 then 75 else 1
  let b : Ptr := if (← loadU8 dest 0) == 1 then 75 else 1
  seed buf 0 e (87+a+b)
  storeU64 e 0 0x69ba7d4503072022
  storeU8 e 8 7
  memcpy (e+9) (ex+42) 32
  memcpy (e+41) (ex+75) 6
  memcpy (e+47) (ex+10) 32
  storeU64 e 79 ((← loadU64 ex 108)+1)
  detail (e+87) old
  arrival (e+87+a) dest ex
  sysLogData buf 1

end Program.CohortCloseEmit
