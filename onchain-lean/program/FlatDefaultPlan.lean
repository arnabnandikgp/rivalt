import FlatDefaultAccounts
import TradeSnapshot

/-! Flat obligations settle at face value. Amounts due to the fund are
kept in internal units until an entire atom can be sent back to it. -/
namespace Program.FlatDefaultPlan
open LeanSVM Owner

abbrev scale : Ptr := 1000000000000
abbrev limb : Ptr := 4194304

@[inline] def loSum (x y : Ptr) := x+y
@[inline] def hiSum (x a y b : Ptr) := a+b+(if x+y < x then 1 else 0)
@[inline] def loFace (x y : Ptr) := 0-(x+y)
@[inline] def hiFace (x a y b : Ptr) :=
  0-hiSum x a y b-(if x+y == 0 then 0 else 1)

/-- Three base-2^22 steps suffice after the 10^27 bound. -/
@[inline] def top (x y : Ptr) := y*1048576 + x/17592186044416
@[inline] def middle (x y : Ptr) := top x y % scale * limb + x / limb % limb
@[inline] def bottom (x y : Ptr) := middle x y % scale * limb + x % limb
@[inline] def whole (x y : Ptr) :=
  (top x y / scale * limb + middle x y / scale) * limb + bottom x y / scale
@[inline] def fraction (x y : Ptr) := bottom x y % scale
@[inline] def draw (x y : Ptr) := whole x y + (if fraction x y == 0 then 0 else 1)
@[inline] def owed (x y prior : Ptr) :=
  prior + (if fraction x y == 0 then 0 else scale-fraction x y)
@[inline] def limited (x y : Ptr) :=
  y < 54210108 || (y == 54210108 && x <= 11515845246265065472)

@[noinline] def current (st risk : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  TradeSnapshot.verify st risk (← loadU64 clock 0) (← loadU64 clock 32)

@[noinline] def identity (risk ip r ix : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 risk 222) == (← loadU64 ix 8)) 6034
  SolanaM.require ((← loadU64 ip 129) == (← loadU64 ix 16) &&
    (← loadU64 r 108) == (← loadU64 ix 24)) 6023

@[noinline] def empty (ip : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 ip 57) == 0) 6012
  let cash ← loadU64 ip 45
  let rem ← loadU64 ip 149
  SolanaM.require (rem < scale && (cash < Cash.cap || (cash == Cash.cap && rem == 0))) 6013
  SolanaM.require (cash == 0 && rem == 0 && (← loadU64 ip 137) == 0) 6012
  SolanaM.require ((← loadU64 ip 65) == 0 && (← loadU64 ip 73) == 0 &&
    (← loadU64 ip 81) == 0 && (← loadU64 ip 89) == 0) 6010

@[noinline] def valid (x a y b : Ptr) : SolanaM Unit := do
  SolanaM.require (Activate.inRange x a 9632337040368467968 5421010862427 &&
    Activate.inRange y b 9632337040368467968 5421010862427) 6010

@[noinline] def member (layout r : Ptr) : SolanaM Unit := do
  let k ← loadU8 r 81
  SolanaM.require ((← loadU16 r 79) < (← loadU16 layout 54) &&
    (k == 0 || (k == 2 && (← loadU64 r 92) == 0 && (← loadU64 r 100) == 0))) 6023

@[noinline] def budget (risk i v j n : Ptr) : SolanaM Ptr := do
  let funded ← loadU64 i 76
  let limit ← loadU64 j 108
  let gross ← loadU64 j 124
  let epoch ← loadU64 j 116
  let active ← loadU64 risk 197
  let prior := if epoch == active then gross else 0
  SolanaM.require (n <= funded && funded <= Cash.cap && funded <= (← loadU64 v 64) &&
    limit <= Cash.cap && gross <= limit && epoch <= active && n <= limit-prior) 6037
  return prior+n

@[noinline] def backing (l pool j w : Ptr) : SolanaM Ptr := do
  SolanaM.require ((← loadU64 pool 56) < 0x8000000000000000 &&
    (← loadU64 j 140) < 0x8000000000000000) 6013
  let total ← SweepFees.total l
  SolanaM.require (total <= (← loadU64 w 64)) 6013
  return total

@[noinline] def capacity (pool j w n : Ptr) : SolanaM Unit := do
  let x ← loadU64 pool 48
  let y ← loadU64 pool 56
  let prior ← loadU64 j 132
  SolanaM.require (limited x y && prior < scale && (← loadU64 j 140) == 0) 6037
  let used := whole x y + (fraction x y + prior + (scale-1)) / scale
  let custody ← loadU64 w 64
  SolanaM.require (used <= custody && used+n <= Cash.cap &&
    n <= 0xffffffffffffffff-custody) 6037

end Program.FlatDefaultPlan
