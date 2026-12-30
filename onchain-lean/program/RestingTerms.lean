import RestingCalc

/-! Placement term checks after argument decoding. Each candidate
occupies 44 bytes. No maker account is consumed when posting an order. -/
namespace Program.RestingTerms
open LeanSVM

@[inline] def trigger (kind : UInt8) (price : UInt64) : SolanaM Unit := do
  SolanaM.require ((kind == 0 && price == 0) ||
    ((kind == 1 || kind == 2) && price > 0 && price <= 1000000000000000)) 6025

@[inline] def epochs (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 4) != 0 && (← loadU64 p 12) != 0 &&
    (← loadU64 p 20) != 0 && (← loadU64 p 28) != 0) 6025

@[inline] def ascending (p q : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU32 p 0) < (← loadU32 q 0)) 6025

@[inline] def splitLots (exact : Bool) (quantity a b c : UInt64) : SolanaM Unit := do
  SolanaM.require (b <= 0xffffffffffffffff-a) 6010
  let first := a+b
  SolanaM.require (c <= 0xffffffffffffffff-first) 6010
  let total := first+c
  if exact then
    SolanaM.require (total == quantity && (a == 0 || b == 0 || c == 0)) 6025
  else
    SolanaM.require (total == 0) 6025

@[noinline] def single (p quantity : Ptr) (exact : Bool) : SolanaM Unit := do
  epochs p
  splitLots exact quantity (← loadU64 p 36) 0 0

@[noinline] def pair (p quantity : Ptr) (exact : Bool) : SolanaM Unit := do
  ascending p (p+44)
  epochs p
  epochs (p+44)
  splitLots exact quantity (← loadU64 p 36) (← loadU64 p 80) 0

@[noinline] def triple (p quantity : Ptr) (exact : Bool) : SolanaM Unit := do
  ascending p (p+44)
  ascending (p+44) (p+88)
  epochs p
  epochs (p+44)
  epochs (p+88)
  splitLots exact quantity (← loadU64 p 36) (← loadU64 p 80) (← loadU64 p 124)

@[noinline] def candidates (p count quantity : Ptr) (exact : Bool) : SolanaM Unit := do
  if count == 1 then single p quantity exact
  else if count == 2 then pair p quantity exact
  else if count == 3 then triple p quantity exact
  else SolanaM.require false 6025

end Program.RestingTerms
