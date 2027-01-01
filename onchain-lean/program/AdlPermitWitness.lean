import Tick
import CancelKeeperRow

/-! Isolated default evidence. The page is a read-only witness. Verify the
hypothetical remainder in a private scratch cell without posting a departure. -/
namespace Program.AdlPermitWitness
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr nextCursor isExecutable dataLen)

@[noinline] def residual (dst cell member : Ptr) : SolanaM Unit := do
  let count ← loadU32 cell 0
  SolanaM.require (count > 0 && (← loadU64 cell 4) == (← loadU64 member 19)) 6023
  Tick.consistent cell member
  SolanaM.require (!(← Wide.less (cell+44) (member+59))) 6010
  storeU32 dst 0 (count-1)
  storeU64 dst 4 (← loadU64 cell 4)
  Wide.sub (dst+12) (cell+12) (member+27)
  Wide.sub (dst+28) (cell+28) (member+43)
  let prior ← Wide.sign (cell+28)
  SolanaM.require (prior == (← Wide.sign (member+43)) || prior == (← Wide.sign (dst+28))) 6010
  Wide.sub (dst+44) (cell+44) (member+59)
  Tick.consistent dst member
  let _ ← Tick.envelope dst
  return ()

@[noinline] def inspect (page member : Ptr) : SolanaM Unit := do
  let i := (← loadU8 member 10).toUInt64
  SolanaM.require (i < 64) 6021
  let cell := page+41+i*60
  let bit := (← loadU64 page 33) &&& (1 <<< i)
  SolanaM.require ((bit == 0) == ((← loadU32 cell 0) == 0)) 6021
  let scratch ← stackAlloc 64
  residual scratch cell member

@[noinline] def page (pid r member acc : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 128
  storeU32 buf 80 0x6b636974
  seed buf 0 (buf+80) 4
  seed buf 16 (r+75) 4
  seed buf 32 (member+1) 1
  seed buf 48 (r+79) 2
  seed buf 64 (member+2) 8
  check ((← tryFindProgramAddress buf 5 pid (buf+88) (buf+120)) == 0)
  requireNonDup acc 6022
  requireKeyEq (keyPtr acc) (buf+88) 6022
  requireKeyEq (ownerPtr acc) pid 6022
  SolanaM.require (!(← isExecutable acc)) 6022
  SolanaM.require ((← dataLen acc) == 4393) 6021
  let p := dataPtr acc
  SolanaM.require ((← loadU64 p 0) == 0x8340c5cf9cc3b1ee && (← loadU8 p 8) == 7 &&
    (← loadU8 p 9) == (← loadU8 buf 120) && (← loadU32 p 10) == (← loadU32 r 75) &&
    (← loadU8 p 14) == (← loadU8 member 1) && (← loadU16 p 15) == (← loadU16 r 79) &&
    (← loadU64 p 17) == (← loadU64 member 2) && (← loadU64 p 25) == 1) 6021
  inspect p member

@[noinline] def indexed (pid start ip layout r : Ptr) : SolanaM Unit := do
  let member ← stackAlloc 88
  Tick.memberImage member ip (ip+81) (← loadU64 ip 45) (← loadU64 layout 46)
  SolanaM.require ((← loadU8 r 81) == 1 && (← loadU8 member 0) == 1 &&
    (← loadU8 r 82) == (← loadU8 member 1) && (← loadU64 r 83) == (← loadU64 member 2) &&
    (← loadU8 r 91) == (← loadU8 member 10) && (← loadU64 r 92) == 1 &&
    (← loadU64 r 100) > 0) 6023
  storeU64 member 19 (← loadU64 r 100)
  page pid r member start

@[noinline] def checkLeg (ip : Ptr) : SolanaM Unit := do
  let q ← loadU64 ip 57
  CancelKeeperRow.position (ip+53) (PlacementPortfolio.size q) (q >= 0x8000000000000000)
  let cash ← loadU64 ip 45
  let fraction ← loadU64 ip 149
  SolanaM.require (fraction < 1000000000000 && (cash < 1000000000000000 ||
    (cash == 1000000000000000 && fraction == 0))) 6013

@[noinline] def membership (pid first n ip layout r : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU16 r 79) < (← loadU16 layout 54)) 6023
  if (← loadU8 r 81) == 2 then
    SolanaM.require ((← Wide.zero (r+92)) && (← loadU32 ip 145) != 0) 6023
    SolanaM.require (n == 0) 6028
  else
    SolanaM.require ((← loadU32 ip 145) == 0) 6023
    SolanaM.require (n > 0) 6022
    indexed pid first ip layout r
    SolanaM.require (n == 1) 6028

@[noinline] def equity (buf ip risk : Ptr) : SolanaM Unit := do
  let q ← loadU64 ip 57
  PlacementTotals.claim buf (ip+53) risk (PlacementPortfolio.size q) (← loadU64 risk 135)
    (q >= 0x8000000000000000)
  Wide.product (buf+16) (← loadU64 ip 45) 1000000000000
  Wide.add buf buf (buf+16)
  Wide.set (buf+16) (← loadU64 ip 149) 0
  Wide.add buf buf (buf+16)

@[inline] def deficit (buf ip risk : Ptr) : SolanaM Unit := do
  equity buf ip risk
  SolanaM.require (← Wide.sign buf) 6033
  Wide.negate buf buf

end Program.AdlPermitWitness
