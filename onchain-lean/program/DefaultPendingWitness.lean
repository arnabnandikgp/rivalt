import AdlPermitWitness

/-! A default witness is checked against the recorded membership. Unlike
pair authorization, neither default transition consults the order count.
A flat position has no tick, but can still have unpaid debt. -/
namespace Program.DefaultPendingWitness
open LeanSVM Owner

@[noinline] def active (dst ip l : Ptr) : SolanaM Unit := do
  let q ← loadU64 ip 57
  let cash ← loadU64 ip 45
  let fraction ← loadU64 ip 149
  let width ← loadU64 l 46
  Wide.set (dst+27) q (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)
  let rem ← stackAlloc 16
  Wide.set rem fraction 0
  Wide.product (dst+59) cash 1000000000000
  Wide.add (dst+59) (dst+59) rem
  Wide.sub (dst+43) (ip+65) (dst+59)
  Wide.sub (dst+43) (dst+43) (ip+81)
  Wide.sub (dst+43) (dst+43) (ip+81+16)
  Wide.sub (dst+43) (dst+43) (ip+81+32)
  Tick.locate dst width

@[noinline] def indexed (pid start ip layout r : Ptr) : SolanaM Unit := do
  let member ← stackAlloc 88
  active member ip layout
  SolanaM.require ((← loadU8 r 81) == 1 && (← loadU8 member 0) == 1 &&
    (← loadU8 r 82) == (← loadU8 member 1) && (← loadU64 r 83) == (← loadU64 member 2) &&
    (← loadU8 r 91) == (← loadU8 member 10) && (← loadU64 r 92) == 1 &&
    (← loadU64 r 100) > 0) 6023
  storeU64 member 19 (← loadU64 r 100)
  AdlPermitWitness.page pid r member start

@[noinline] def membership (pid first n ip layout r : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU16 r 79) < (← loadU16 layout 54)) 6023
  let tag ← loadU8 r 81
  if tag == 2 then
    SolanaM.require (← Wide.zero (r+92)) 6023
    SolanaM.require (n == 0) 6028
  else if (← loadU64 ip 57) == 0 then
    SolanaM.require (tag == 0) 6023
    SolanaM.require (n == 0) 6028
  else
    SolanaM.require (n > 0) 6022
    indexed pid first ip layout r
    SolanaM.require (n == 1) 6028

end Program.DefaultPendingWitness
