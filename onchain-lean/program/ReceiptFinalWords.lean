import ReceiptFinalAccounts
import Wide

namespace Program.ReceiptFinalWords
open LeanSVM Owner
/-- A stored little-endian pair. The bound checks precede signed arithmetic. -/
structure Pair where
  lo : Ptr
  hi : Ptr

namespace Pair
@[inline] def load (p off : Ptr) : SolanaM Pair := do
  return ⟨← loadU64 p off,← loadU64 p (off+8)⟩

@[inline] def store (a : Pair) (p off : Ptr) : SolanaM Unit := do
  storeU64 p off a.lo
  storeU64 p (off+8) a.hi

@[inline] def small (n : Ptr) : Pair := ⟨n,0⟩
@[inline] def signed (n : Ptr) : Pair := ⟨n,if n < 0x8000000000000000 then 0 else 0xffffffffffffffff⟩
@[inline] def negative (a : Pair) : Bool := decide ( a.hi >= 0x8000000000000000)
@[inline] def zero (a : Pair) := (a.lo ||| a.hi) == 0
@[inline] def same (a b : Pair) := a.lo == b.lo && a.hi == b.hi
@[inline] def lt (a b : Pair) := a.hi < b.hi || (a.hi == b.hi && a.lo < b.lo)
@[inline] def slt (a b : Pair) := if a.negative == b.negative then a.lt b else a.negative
@[inline] def add (a b : Pair) : Pair :=
  ⟨a.lo+b.lo,a.hi+b.hi+(if a.lo+b.lo < a.lo then 1 else 0)⟩
@[inline] def sub (a b : Pair) : Pair :=
  ⟨a.lo-b.lo,a.hi-b.hi-(if a.lo < b.lo then 1 else 0)⟩
@[inline] def neg (a : Pair) : Pair :=
  ⟨0-a.lo,0-a.hi-(if a.lo == 0 then 0 else 1)⟩
@[inline] def select (ok : Bool) (x y : Pair) : Pair :=
  ⟨if ok then x.lo else y.lo,if ok then x.hi else y.hi⟩
@[inline] def choose (a : Pair) (flip : Bool) : Pair := select flip a.neg a
@[inline] def abs (a : Pair) := a.choose a.negative
@[inline] def limited (a : Pair) := FlatDefaultPlan.limited a.lo a.hi
@[inline] def atoms (a : Pair) := FlatDefaultPlan.whole a.lo a.hi
@[inline] def dust (a : Pair) := FlatDefaultPlan.fraction a.lo a.hi
@[inline] def ceiling (a : Pair) := FlatDefaultPlan.draw a.lo a.hi
@[inline] def times (a : Pair) (n : Ptr) : Pair :=
  ⟨a.lo*n,Wide.highProduct a.lo n+a.hi*n⟩
@[inline] def units (n : Ptr) := (small n).times 1000000000000
@[inline] def fits (a : Pair) (n : Ptr) :=
  Wide.highProduct a.hi n == 0 && Wide.highProduct a.lo n <= 0xffffffffffffffff-a.hi*n
@[inline] def priceCap : Pair := ⟨3875820019684212736,54⟩
@[inline] def tickCap : Pair := ⟨5076944270305263616,54210108624⟩
end Pair

end Program.ReceiptFinalWords
