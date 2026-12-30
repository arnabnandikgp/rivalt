import MakerCurve

namespace Program.MakerQuoteMath
open LeanSVM Owner

/- Offsets over a prefix use arithmetic progressions. A validated
inactive record has endpoint zero and contributes nothing. -/
@[noinline] def area (base i quantity : Ptr) : SolanaM Ptr := do
  let p := base + i*24
  let finish ← loadU64 p 0
  let start ← if i == 0 then pure 0 else loadU64 (p-24) 0
  let endAt := if quantity < finish then quantity else finish
  if endAt <= start then return 0
  let n := endAt-start
  let offset ← loadU64 p 8
  let slope ← loadU64 p 16
  return n*offset + (slope*n*(n-1))/2

@[noinline] def offsets (p q : Ptr) : SolanaM Ptr := do
  let x0 ← area p 0 q
  let x1 ← area p 1 q
  let x2 ← area p 2 q
  let x3 ← area p 3 q
  let x4 ← area p 4 q
  let x5 ← area p 5 q
  let x6 ← area p 6 q
  let x7 ← area p 7 q
  return x0+x1+x2+x3+x4+x5+x6+x7

@[noinline] def point (base i index : Ptr) : SolanaM Ptr := do
  let p := base + i*24
  let finish ← loadU64 p 0
  if index >= finish then return 0
  let start ← if i == 0 then pure 0 else loadU64 (p-24) 0
  if index < start then return 0
  let offset ← loadU64 p 8
  let slope ← loadU64 p 16
  return offset + slope*(index-start)

@[noinline] def spread (p index : Ptr) : SolanaM Ptr := do
  let x0 ← point p 0 index
  let x1 ← point p 1 index
  let x2 ← point p 2 index
  let x3 ← point p 3 index
  let x4 ← point p 4 index
  let x5 ← point p 5 index
  let x6 ← point p 6 index
  let x7 ← point p 7 index
  return x0+x1+x2+x3+x4+x5+x6+x7

/- x is 200 million plus the signed distance along this trade.
It increases by one per lot on either side. -/
@[noinline] def potential (x step : Ptr) : SolanaM Ptr := do
  SolanaM.require (step != 0) 6004
  let d := if x >= 200000000 then x-200000000 else 200000000-x
  let q := d/step
  if q == 0 then return 0
  return (step*q*(q-1))/2 + q*(d-q*step)

@[noinline] def marginal (x step tick : Ptr) : SolanaM Ptr := do
  SolanaM.require (step != 0) 6004
  if x >= 200000000 then return ((x-200000000)/step)*tick
  return 0 - ((199999999-x)/step)*tick

@[noinline] def checkPrice (p index x shape side anchor : Ptr) : SolanaM Unit := do
  let offset ← spread p index
  let step ← loadU64 shape 11
  let tick ← loadU64 shape 19
  let delta ← marginal x step tick
  let adjustment := offset+delta
  let price := if side == 0 then anchor+adjustment else anchor-adjustment
  SolanaM.require (0 < price && price <= 1000000) 6004

@[noinline] def gross (p consumed lots x shape side anchor : Ptr) : SolanaM Ptr := do
  checkPrice p consumed x shape side anchor
  checkPrice p (consumed+lots-1) (x+lots-1) shape side anchor
  let step ← loadU64 shape 11
  let tick ← loadU64 shape 19
  let first ← potential x step
  let last ← potential (x+lots) step
  let prior ← offsets p consumed
  let next ← offsets p (consumed+lots)
  let adjustment := next-prior+(last-first)*tick
  let price := if side == 0 then anchor*lots+adjustment else anchor*lots-adjustment
  SolanaM.require (lots <= price && price <= lots*1000000) 6004
  return price

end Program.MakerQuoteMath
