import Tick

/-! Isolated cancellation starts with at least one order. Its old
membership was deferred, so reuse the single member buffer for the new
image. The slot has already changed in the isolated account. The claims,
cash, fractional cash and lots in that account are still the original ones.
A page is required only for a newly live, order-free position. -/
namespace Program.CancelMovement
open LeanSVM

@[noinline] def prepare (ctx ip layout : Ptr) : SolanaM Unit := do
  Tick.memberImage (ctx+240) ip (ip+81) (← loadU64 ip 45) (← loadU64 layout 46)

@[inline] def check (r : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 r 108) != 0xffffffffffffffff) 6010

@[noinline] def select (ctx r : Ptr) (live : Bool) : SolanaM Unit := do
  if live then
    let page ← Tick.page ctx r (ctx+240)
    storeU64 ctx 416 page
  check r

@[noinline] def plan (ctx r ip layout : Ptr) : SolanaM Unit := do
  prepare ctx ip layout
  select ctx r ((← loadU8 (ctx+240) 0) == 1)

end Program.CancelMovement
