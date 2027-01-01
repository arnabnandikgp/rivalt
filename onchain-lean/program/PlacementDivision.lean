import Wide

/-! In-place unsigned division for the allocation of basis on a
partial close. Both divisors are positive and at most 100,000,000.
The quotient can span both words. -/
namespace Program.PlacementDivision
open LeanSVM

@[noinline] def divide (p d : Ptr) : SolanaM Ptr := do
  let hi ← loadU64 p 8
  let lo ← loadU64 p 0
  let a : Ptr := (hi%d) * (65536 : UInt64) + (lo >>> (48 : UInt64))
  let b : Ptr := (a%d) * (65536 : UInt64) + ((lo >>> (32 : UInt64)) &&& 65535)
  let c : Ptr := (b%d) * (65536 : UInt64) + ((lo >>> (16 : UInt64)) &&& 65535)
  let e : Ptr := (c%d) * (65536 : UInt64) + (lo &&& 65535)
  Wide.set p ((((a/d)*65536 + b/d)*65536 + c/d)*65536 + e/d) (hi/d)
  return e%d

@[inline] def bump (p k : Ptr) : SolanaM Unit := do
  let lo ← loadU64 p 0
  let hi ← loadU64 p 8
  let sum : UInt64 := lo + k
  Wide.set p sum (hi + (if sum < lo then 1 else 0))

@[noinline] def portion (dst basis closed old : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.abs dst basis
  let _ ← divide dst 1000000
  Wide.times dst dst closed
  let remainder ← divide dst old
  Wide.times dst dst 1000000
  if short then Wide.negate dst dst
  else if remainder != 0 then bump dst 1000000

end Program.PlacementDivision
