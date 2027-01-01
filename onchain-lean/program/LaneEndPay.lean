import LaneEndResidual

namespace Program.LaneEndPay
open LeanSVM Owner

open LaneEndResidual

@[noinline] def credit (m l amount : Ptr) : SolanaM Unit := do
  let active ← loadU64 l 44
  let fee ← loadU64 l 52
  let pool ← loadU64 l 60
  let cap : UInt64 := 1000000000000000
  SolanaM.require (active <= cap && fee <= cap-active && pool <= cap-active-fee && amount <= pool) 6013
  bump l 68
  storeU64 l 60 (pool-amount)
  storeU64 l 44 (active+amount)
  let cash ← loadU64 m 83
  SolanaM.require (amount <= cap && cash <= cap-amount) 6010
  storeU64 m 83 (cash+amount)

@[noinline] def logRelease (ma pos r fraction prior amount : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 216
  let e := buf+16
  let m := AccountView.dataPtr ma
  storeU64 buf 0 e
  storeU64 buf 8 193
  storeU64 e 0 0x1fc9f21f01871a34
  storeU8 e 8 7
  memcpy (e+9) (m+10) 32
  memcpy (e+41) (AccountView.keyPtr pos) 32
  memcpy (e+73) (AccountView.keyPtr ma) 32
  memcpy (e+105) (m+42) 32
  storeU64 e 137 fraction
  storeU64 e 145 prior
  storeU64 e 153 0
  storeU64 e 161 (← loadU64 r 76)
  storeU64 e 169 0
  storeU64 e 177 amount
  storeU64 e 185 (← loadU64 r 92)
  sysLogData buf 1

/-- Divide first. Adding a full-width lane fraction directly to the owner's
remainder can overflow even when the credit and retained units both fit. -/
@[noinline] def release (ma pos n pid : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr pos
  SolanaM.require (n <= 64) 6011
  validate pos n 0
  let fraction ← loadU64 p 149
  if fraction == 0 then
    SolanaM.require (n == 0) 6028
    return ()
  SolanaM.require ((← loadU16 m 80) == 0) 6012
  let r ← inputAddr (← residual pos n m pid) 100
  let prior ← loadU64 r 76
  let scale : UInt64 := 1000000000000
  SolanaM.require ((← loadU64 r 84) == 0 && prior < scale) 6013
  let small := fraction % scale + prior
  let amount := fraction / scale + small / scale
  if amount > 0 then
    let l ← inputAddr (← ledger pos n m pid) 76
    credit m l amount
  bump r 92
  storeU64 r 76 (small % scale)
  storeU64 p 149 0
  SolanaM.require (n == (if amount == 0 then 1 else 3)) 6028
  logRelease ma pos r fraction prior amount

end Program.LaneEndPay
