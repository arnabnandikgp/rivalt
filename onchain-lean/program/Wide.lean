import Activate

/-! Integer helpers for the local funding engine. A value is a pair of
little-endian words. In-place operations read both inputs before writing.
Callers bound products and sums before using these low 128-bit operations. -/
namespace Program.Wide
open LeanSVM Owner

@[inline] def set (dst lo hi : Ptr) : SolanaM Unit := do
  storeU64 dst 0 lo
  storeU64 dst 8 hi

@[inline] def copy (dst src : Ptr) : SolanaM Unit := do
  set dst (← loadU64 src 0) (← loadU64 src 8)

@[inline] def sign (x : Ptr) : SolanaM Bool := do
  return (← loadU64 x 8) >= 0x8000000000000000

@[inline] def zero (x : Ptr) : SolanaM Bool := do
  return ((← loadU64 x 0) ||| (← loadU64 x 8)) == 0

@[noinline] def less (x y : Ptr) : SolanaM Bool := do
  let a ← loadU64 x 8
  let b ← loadU64 y 8
  return a < b || (a == b && (← loadU64 x 0) < (← loadU64 y 0))

@[noinline] def add (dst x y : Ptr) : SolanaM Unit := do
  let low ← loadU64 x 0
  let sum := low + (← loadU64 y 0)
  let carry : UInt64 := if sum < low then 1 else 0
  set dst sum ((← loadU64 x 8) + (← loadU64 y 8) + carry)

@[noinline] def sub (dst x y : Ptr) : SolanaM Unit := do
  let a ← loadU64 x 0
  let b ← loadU64 y 0
  let borrow : UInt64 := if a < b then 1 else 0
  set dst (a-b) ((← loadU64 x 8) - (← loadU64 y 8) - borrow)

@[noinline] def negate (dst src : Ptr) : SolanaM Unit := do
  let low ← loadU64 src 0
  let high ← loadU64 src 8
  let borrow : UInt64 := if low == 0 then 0 else 1
  set dst (0-low) (0-high-borrow)

@[noinline] def abs (dst src : Ptr) : SolanaM Unit := do
  if ← sign src then negate dst src else copy dst src

-- Carry the first cross term before multiplying by the high half.
@[inline] def highProduct (a b : UInt64) : UInt64 :=
  let alo := a &&& 0xffffffff
  let blo := b &&& 0xffffffff
  let ahi := a >>> 32
  let bhi := b >>> 32
  let t := ahi*blo + ((alo*blo) >>> 32)
  let u := alo*bhi + (t &&& 0xffffffff)
  ahi*bhi + (t >>> 32) + (u >>> 32)

@[noinline] def product (dst a b : Ptr) : SolanaM Unit := do
  set dst (a*b) (highProduct a b)

@[noinline] def times (dst x factor : Ptr) : SolanaM Unit := do
  let a ← loadU64 x 0
  let b ← loadU64 x 8
  set dst (a*factor) (highProduct a factor + b*factor)

@[inline] def scale (dst : Ptr) : SolanaM Unit :=
  set dst 0x35c9adc5dea00000 0x36

-- For 0 ≤ a ≤ d, process the next binary digit of b. The temporary
-- remainder 2*r + bit*a is below 3*d, so two corrections suffice.
@[noinline] def step (q r a d bit : Ptr) : SolanaM Unit := do
  add r r r
  if bit != 0 then add r r a
  let first := !(← less r d)
  if first then sub r r d
  let second := !(← less r d)
  if second then sub r r d
  let digit : UInt64 := if second then 2 else if first then 1 else 0
  let old ← loadU64 q 0
  let low := (old <<< 1) + digit
  let carry : UInt64 := if low < digit then 1 else 0
  set q low (((← loadU64 q 8) <<< 1) + (old >>> 63) + carry)

@[noinline] def octet (q r a d byte : Ptr) : SolanaM Unit := do
  step q r a d (byte &&& 128)
  step q r a d (byte &&& 64)
  step q r a d (byte &&& 32)
  step q r a d (byte &&& 16)
  step q r a d (byte &&& 8)
  step q r a d (byte &&& 4)
  step q r a d (byte &&& 2)
  step q r a d (byte &&& 1)

-- Compute q,r for a*b/d. The inputs are magnitudes and the quotient
-- and discarded remainder receive the sign of the numerator together.
@[noinline] def divide (q r a b d : Ptr) (negative : Bool) : SolanaM Unit := do
  check (!(← zero d) && !(← less d a) && (← loadU64 d 8) < 0x4000000000000000)
  check ((← loadU64 b 8) < 256)
  set q 0 0
  set r 0 0
  octet q r a d (← loadU8 b 8).toUInt64
  octet q r a d (← loadU8 b 7).toUInt64
  octet q r a d (← loadU8 b 6).toUInt64
  octet q r a d (← loadU8 b 5).toUInt64
  octet q r a d (← loadU8 b 4).toUInt64
  octet q r a d (← loadU8 b 3).toUInt64
  octet q r a d (← loadU8 b 2).toUInt64
  octet q r a d (← loadU8 b 1).toUInt64
  octet q r a d (← loadU8 b 0).toUInt64
  if negative then
    negate q q
    negate r r

end Program.Wide
