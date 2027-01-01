import LaneCashGuard

namespace Program.LaneCashRisk
open LeanSVM Owner

-- Offsets 0..431 retain the tick, snapshot and row layout used for
-- isolated releases. The last words hold price, index and the new fraction.
@[noinline] def previous (ctx p r a : Ptr) : SolanaM Unit := do
  let q ← loadU64 p 57
  let short := q >= 0x8000000000000000
  Collect.position (p+53) (if short then 0-q else q) short
  let cash ← loadU64 p 45
  let f ← loadU64 p 149
  SolanaM.require (f < 1000000000000 && (cash < 1000000000000000 ||
    (cash == 1000000000000000 && f == 0))) 6013
  Tick.before ctx r p a
  let old := ctx+240
  if (← loadU8 old 0) == 1 then
    let page ← inputAddr (← loadU64 ctx 416) 4393
    let cell ← Tick.cellAt page old
    let scratch ← stackAlloc 64
    memcpy scratch cell 60
    let count ← loadU32 cell 0
    SolanaM.require (count > 0 && !(← Wide.less (cell+44) (old+59))) 6023
    storeU32 scratch 0 (count-1)
    Wide.sub (scratch+12) (cell+12) (old+27)
    Wide.sub (scratch+28) (cell+28) (old+43)
    Wide.sub (scratch+44) (cell+44) (old+59)
    Tick.consistent scratch old
    let _ ← Tick.envelope scratch
    return ()

/-- Recover the debt tail from the gap to its ceiling. Only a fully
covered positive tail saves a whole debit. Keep the original resource
credit at row+48 even if this reduces the debit to zero. -/
@[noinline] def splitDebt (ctx fraction : Ptr) : SolanaM Unit := do
  let debt := ctx+208
  let dust := ctx+224
  let n ← Collect.ceiling debt 1000000000000
  Wide.product dust n 1000000000000
  Wide.sub dust dust debt
  let gap ← loadU64 dust 0
  if gap == 0 then
    storeU64 ctx 144 n
    storeU64 ctx 464 fraction
  else
    let tail := 1000000000000 - gap
    if fraction >= tail then
      storeU64 ctx 144 (n-1)
      storeU64 ctx 464 (fraction-tail)
      Wide.set dust 0 0
    else
      storeU64 ctx 144 n
      storeU64 ctx 464 0
      storeU64 dust 0 (gap+fraction)

@[noinline] def mark (ctx p risk size stress : Ptr) (short : Bool) : SolanaM Unit := do
  let raw ← loadU64 risk 135
  let scratch ← stackAlloc 48
  Wide.product (ctx+432) raw 1000000
  Wide.copy (ctx+448) (risk+181)
  Wide.product scratch size raw
  Wide.times (ctx+96) scratch (← loadU16 risk 177).toUInt64
  Wide.times (ctx+80) scratch stress
  Wide.times scratch scratch 1000000
  if short then Wide.negate scratch scratch
  Wide.sub scratch scratch (p+65)
  Wide.add scratch scratch (ctx+176)
  Wide.add scratch scratch (ctx+192)
  if ← Wide.sign scratch then Wide.negate (ctx+112) scratch

@[noinline] def funded (ctx p n : Ptr) : SolanaM Ptr := do
  let cash ← loadU64 p 45
  let held ← loadU64 p 137
  let charge ← loadU64 ctx 144
  SolanaM.require (charge <= cash && n <= cash-charge) 6012
  let left := cash-charge-n
  let normal ← Collect.ceiling (ctx+96) 10000000000
  let stress ← Collect.ceiling (ctx+80) 10000000000
  SolanaM.require (held <= left && normal <= left-held && stress <= left-held-normal) 6012
  let spare ← stackAlloc 32
  Wide.product spare (left-held-normal-stress) 1000000000000
  Wide.set (spare+16) (← loadU64 ctx 464) 0
  Wide.add spare spare (spare+16)
  SolanaM.require (!(← Wide.less spare (ctx+112))) 6012
  return left

@[noinline] def prepare (ctx p l b n : Ptr) : SolanaM Ptr := do
  let risk ← Collect.snapshot ctx (p+53)
  let q ← loadU64 p 57
  let short := q >= 0x8000000000000000
  let size := if short then 0-q else q
  let lots ← loadU64 l 142
  let reserved ← loadU64 l 150
  let stress := (← loadU16 b 50).toUInt64
  SolanaM.require (n > 0 && reserved <= lots && size <= lots-reserved && stress <= 10000) 6012
  Collect.settle (p+53) risk (ctx+160) size short
  splitDebt ctx (← loadU64 p 149)
  mark ctx p risk size stress short
  funded ctx p n

end Program.LaneCashRisk
