import Observe
import Register

/-! Schema-7 local activation with four unordered fee counter witnesses. -/
namespace Program.Activate
open LeanSVM Owner

@[noinline] def insurance (m ins pid : Ptr) : SolanaM Unit := do
  Govern.record ins pid 92 0xe1970b03a7939a88 6013
  let a := AccountView.dataPtr ins
  requireKeyEq (a+10) (AccountView.keyPtr m)
  let buf ← stackAlloc 88
  storeU32 buf 48 0x736e69
  seed buf 0 (buf+48) 3
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (a+9) 1
  Govern.checkAddress ins pid buf 3 (buf+56)
  SolanaM.require ((← loadU64 a 76) > 0) 6013

@[noinline] def lane (m acc pid : Ptr) (budget : Bool) : SolanaM Unit := do
  let buf ← stackAlloc 112
  if budget then
    Govern.record acc pid 76 0x462906f4ce9d4e28 6011
    storeU64 buf 64 0x657275736f707865
    storeU32 buf 72 0x7061635f
  else
    Govern.record acc pid 69 0xdbdd449ca22fbbe7
    storeU32 buf 64 0x656566
  let a := AccountView.dataPtr acc
  requireKeyEq (a+10) (AccountView.keyPtr m)
  storeU16 buf 76 0
  seed buf 0 (buf+64) (if budget then 12 else 3)
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (a+9) 1
  Govern.checkAddress acc pid buf 4 (buf+80)
  if budget then
    let assigned ← loadU64 a 60
    SolanaM.require (assigned > 0 && assigned <= (← loadU64 a 42)) 6011
  else
    SolanaM.require ((← loadU16 a 42) == 0) 6004

@[inline] def consistent (atoms fills : UInt64) : Bool :=
  fills <= atoms && ((fills == 0) == (atoms == 0))

@[noinline] def counter (m acc pid : Ptr) : SolanaM UInt64 := do
  Govern.record acc pid 59 0x1e6c9e98d01fc90f 6013
  let a := AccountView.dataPtr acc
  let shard ← loadU8 a 10
  SolanaM.require (shard < 4 && consistent (← loadU64 a 43) (← loadU64 a 51)) 6013
  requireKeyEq (a+11) (AccountView.keyPtr m) 6013
  let buf ← stackAlloc 104
  storeU64 buf 48 0x6e756f635f656566
  storeU32 buf 56 0x726574
  seed buf 0 (buf+48) 11
  seed buf 16 (AccountView.keyPtr m) 32
  seed buf 32 (a+10) 1
  SolanaM.require ((← tryFindProgramAddress buf 3 pid (buf+64) (buf+96)) == 0) 6013
  requireKeyEq (buf+64) (AccountView.keyPtr acc) 6013
  SolanaM.require ((← loadU8 buf 96) == (← loadU8 a 9)) 6013
  return 1 <<< shard.toUInt64

@[inline] def inRange (lo hi boundLo boundHi : UInt64) : Bool :=
  if hi < 0x8000000000000000 then hi < boundHi || (hi == boundHi && lo <= boundLo)
  else
    let floorHigh := 0-boundHi-1
    floorHigh < hi || (hi == floorHigh && 0-boundLo <= lo)

@[noinline] def ordinary (a rev : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 a 213) == 0) 6020
  let profile ← loadU8 a 10
  SolanaM.require ((profile == 1 || profile == 2) && (← loadU64 a 230) > 0 &&
    (← loadU64 a 169) == rev) 6018
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let pubSlot ← loadU64 a 119
  let pubTime ← loadU64 a 127
  SolanaM.require (pubSlot <= slot && slot-pubSlot <= 4000 &&
    now < 0x8000000000000000 && pubTime <= now && now-pubTime <= 600) 6018
  let next ← loadU64 a 205
  SolanaM.require (now < next && next < 0x8000000000000000) 6019
  SolanaM.require ((← loadU64 a 214) > 0) 6020
  let price ← loadU64 a 135
  let hi ← loadU64 a 143
  -- Multiplication by 10^6 is checked before the price domain.
  SolanaM.require (inRange price hi 0xc69b5a63f9a49c2c 0x8637bd05af6) 6010
  let initial ← loadU16 a 177
  let maintenance ← loadU16 a 179
  SolanaM.require (hi == 0 && price > 0 && price <= 1000000000000000 &&
    inRange (← loadU64 a 181) (← loadU64 a 189) 0x35c9adc5dea00000 0x36 &&
    maintenance < 10000 && maintenance <= initial && initial <= 10000) 6007

@[noinline] def transition (st a rev : Ptr) : SolanaM Unit := do
  let status ← loadU8 st 50
  SolanaM.require ((status == 0 || status == 3) && (← loadU64 st 42) == rev) 6007
  ordinary a rev
  Owner.bump st 42
  storeU8 st 50 2
  storeU64 a 169 (rev+1)
  Owner.bump a 230

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  SolanaM.require (n >= 14) 6013
  let g := Input.firstAccount input
  let p ← AccountView.nextCursor g
  let d ← AccountView.nextCursor p
  let m ← AccountView.nextCursor d
  let st ← AccountView.nextCursor m
  let a ← AccountView.nextCursor st
  let ins ← AccountView.nextCursor a
  let fees ← AccountView.nextCursor ins
  let budget ← AccountView.nextCursor fees
  let layout ← AccountView.nextCursor budget
  let c0 ← AccountView.nextCursor layout
  let c1 ← AccountView.nextCursor c0
  let c2 ← AccountView.nextCursor c1
  let c3 ← AccountView.nextCursor c2
  let after ← AccountView.nextCursor c3
  requireNonDup c0 6008
  requireNonDup c1 6008
  requireNonDup c2 6008
  requireNonDup c3 6008
  if n > 14 then
    requireNonDup after 6008
    SolanaM.fail 6028
  let ix ← Input.instructionDataAt after
  let pid ← Input.programIdAt after
  check (ix.len >= 16)
  check ((← loadU64 ix.ptr 0) == 0x1882e47b7b8cc2aa)
  Govern.authority g p d pid
  Observe.market d m st pid 6004
  requireWritable st
  Govern.risk d m a pid
  insurance m ins pid
  lane m fees pid false
  lane m budget pid true
  Register.layout layout pid
  requireKeyEq (AccountView.dataPtr layout+10) (AccountView.keyPtr d)
  SolanaM.require ((← loadU32 (AccountView.dataPtr layout) 42) ==
    (← loadU32 (AccountView.dataPtr m) 42)) 6021
  let mask := (← counter m c0 pid) ||| (← counter m c1 pid) |||
    (← counter m c2 pid) ||| (← counter m c3 pid)
  SolanaM.require (mask == 15) 6013
  transition (AccountView.dataPtr st) (AccountView.dataPtr a) (← loadU64 ix.ptr 8)

end Program.Activate
