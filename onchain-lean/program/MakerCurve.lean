import Create

namespace Program.MakerCurve
open LeanSVM Owner

/-! Structural limits for both configuration paths. Inactive regions
must be zero. The previous endpoint and marginal offset are carried
across each side independently. -/
@[noinline] def region (base count index prior : Ptr) : SolanaM Ptr := do
  let p := base + index*24
  let stop ← loadU64 p 0
  let offset ← loadU64 p 8
  let slope ← loadU64 p 16
  if index >= count then
    SolanaM.require (stop == 0 && offset == 0 && slope == 0) 6004
    return prior
  let start ← if index == 0 then pure 0 else loadU64 (p-24) 0
  SolanaM.require (start < stop && stop <= 100000000 && prior <= offset &&
    offset <= 1000000 && slope <= 1000) 6004
  let last := offset + slope * (stop - start - 1)
  SolanaM.require (last <= 1000000) 6004
  return last

@[noinline] def ladder (base count : Ptr) : SolanaM Unit := do
  SolanaM.require (count <= 8) 6004
  let x1 ← region base count 0 0
  let x2 ← region base count 1 x1
  let x3 ← region base count 2 x2
  let x4 ← region base count 3 x3
  let x5 ← region base count 4 x4
  let x6 ← region base count 5 x5
  let x7 ← region base count 6 x6
  let _ ← region base count 7 x7
  return ()

@[noinline] def validate (shape : Ptr) : SolanaM Unit := do
  let mode ← loadU8 shape 0
  let ttl ← loadU16 shape 1
  let target ← loadU64 shape 3
  let step ← loadU64 shape 11
  let tick ← loadU64 shape 19
  let long ← loadU64 shape 27
  let short ← loadU64 shape 35
  let bids ← loadU8 shape 43
  let asks ← loadU8 shape 44
  SolanaM.require ((mode == 0 || mode == 1 || mode == 3) && 0 < ttl && ttl <= 800 &&
    (target <= 100000000 || target >= 18446744073609551616) && 0 < step && step <= 100000000 &&
    tick <= 1000 && long <= 100000000 && short <= 100000000 && (bids != 0 || asks != 0)) 6004
  ladder (shape+45) bids.toUInt64
  ladder (shape+237) asks.toUInt64

@[noinline] def updater (key : Ptr) (expiry : Ptr) : SolanaM Unit := do
  let clk ← stackAlloc 40
  check ((← getClock clk) == 0)
  let slot ← loadU64 clk 0
  let live ← Create.nonzero key
  SolanaM.require ((live && slot < expiry) || (!live && expiry == 0)) 6002

end Program.MakerCurve
