import ReceiptMaterialAccounts

namespace Program.ReceiptMaterialPlan
open LeanSVM Owner
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load units small)
open ReceiptFinalInterval (byQty)

/-- Historical weight includes the exact funded remainder of this member. -/
@[inline] def funds (ip : Ptr) : SolanaM Pair := do
  return (units (← loadU64 ip 45)).add (small (← loadU64 ip 149))

@[inline] def weight (ip : Ptr) (cash : Pair) : SolanaM Pair := do
  let a := (← load ip 65).sub cash
  let b := a.sub (← load ip 97)
  return (b.sub (← load ip 113)).sub (← load ip 81)

/-- Equivalent to Euclidean tick division with the stored page and offset.
The strict boundary switches sides for negative quantities. -/
@[inline] def member (ip r : Ptr) (q w : Pair) : SolanaM Unit := do
  SolanaM.require (!q.zero && (← loadU64 ip 137) == 0 && q.negative == ((← loadU8 r 80) == 1) &&
    (← loadU8 r 89) < 64) 6023
  let left ← ReceiptFinalInterval.lower r
  let x := byQty left q
  let y := byQty (left.add (← load r 138)) q
  SolanaM.require (if q.negative then y.slt w && !(x.slt w) else !(w.slt x) && w.slt y) 6023

@[inline] def valuation (r : Ptr) (q w : Pair) : SolanaM Pair := do
  return (byQty ((← load r 154).sub (← load r 170)) q).sub w

@[inline] def credit (x : Pair) := Pair.select x.negative (small 0) x
@[inline] def cancelled (x : Pair) := Pair.select x.negative x.neg (small 0)

@[inline] def progress (r g : Ptr) (x : Pair) : SolanaM Unit := do
  let count ← loadU32 g 42
  let net := (← load g 46).sub x
  let paid := (← load g 62).add (credit x)
  let debt := (← load g 78).add (cancelled x)
  SolanaM.require (count != 0 && !(← load r 306).lt paid && !(← load r 354).lt debt &&
    (count != 1 || net.zero)) 6023

@[noinline] def prior (res count : Ptr) : SolanaM Ptr := do
  if count == 9 then
    let dust ← load res 76
    SolanaM.require (dust.hi == 0 && dust.lo < 1000000000000) 6013
    SolanaM.require ((← loadU64 res 92) != 0xffffffffffffffff) 6010
    return dust.lo
  else return 0

@[noinline] def admit (ma ip rec l g count whole : Ptr) : SolanaM Unit := do
  if count == 9 then
    SolanaM.require (whole <= Cash.cap && (← loadU64 ma 83) <= Cash.cap-whole) 6010
  let _ ← SweepFees.total l
  SolanaM.require (whole <= (← loadU64 l 60)) 6013
  SolanaM.require ((← loadU64 ma 101) != 0xffffffffffffffff &&
    (← loadU64 ip 129) != 0xffffffffffffffff && (← loadU64 rec 108) != 0xffffffffffffffff &&
    (← loadU64 rec 116) != 0xffffffffffffffff && (← loadU64 l 68) != 0xffffffffffffffff &&
    (← loadU64 g 95) != 0xffffffffffffffff) 6010

@[noinline] def balance (ma count whole : Ptr) : SolanaM Unit := do
  storeU64 ma 83 ((← loadU64 ma 83)+(if count == 9 then whole else 0))
  FlatDefault.step ma 101

@[noinline] def position (ip count whole dust : Ptr) : SolanaM Unit := do
  storeU64 ip 45 (if count == 9 then 0 else whole)
  storeU64 ip 57 0
  Wide.set (ip+65) 0 0
  Wide.set (ip+81) 0 0
  Wide.set (ip+97) 0 0
  Wide.set (ip+113) 0 0
  FlatDefault.step ip 129
  storeU64 ip 149 (if count == 9 then 0 else dust)

@[noinline] def unindex (rec : Ptr) : SolanaM Unit := do
  storeU8 rec 81 0
  storeU16 rec 82 0
  storeU64 rec 84 0
  Wide.set (rec+92) 0 0
  FlatDefault.step rec 108
  FlatDefault.step rec 116

@[noinline] def ledger (l whole : Ptr) : SolanaM Unit := do
  storeU64 l 44 ((← loadU64 l 44)+whole)
  storeU64 l 60 ((← loadU64 l 60)-whole)
  FlatDefault.step l 68

@[inline] def post (g : Ptr) (x : Pair) : SolanaM Unit := do
  let left ← loadU32 g 42
  let signed := (← load g 46).sub x
  let paid := (← load g 62).add (credit x)
  let debt := (← load g 78).add (cancelled x)
  storeU32 g 42 (left-1)
  Wide.set (g+46) signed.lo signed.hi
  Wide.set (g+62) paid.lo paid.hi
  Wide.set (g+78) debt.lo debt.hi
  FlatDefault.step g 95

@[noinline] def retain (res count dust : Ptr) : SolanaM Unit := do
  if count == 9 then
    Wide.set (res+76) dust 0
    FlatDefault.step res 92

end Program.ReceiptMaterialPlan
