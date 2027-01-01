import ReceiptFinalWords

namespace Program.ReceiptFinalInterval
open LeanSVM Owner
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load small priceCap tickCap units)

/-- The account layout stores fine-index width. A market tick can be
wider than one u64. An accepted endpoint fits well inside 10³⁰ because
|q| ≥ 1, |price-index| ≤ 2 ⋅ 10²¹ and the funded deficit and claim
bounds are at most 10²⁷. -/
@[inline] def lower (r : Ptr) : SolanaM Pair := do
  let page ← loadU64 r 81
  let off := (← loadU8 r 89).toUInt64
  let width ← load r 138
  SolanaM.require (!width.zero && !priceCap.lt width) 6013
  let tick := ((Pair.signed page).times 64).add (small off)
  let base := tick.abs
  let a := Pair.select (base.hi == 0) width base
  let n := if base.hi == 0 then base.lo else width.lo
  let value := a.times n
  SolanaM.require ((base.hi == 0 || width.hi == 0) && a.fits n) 6010
  SolanaM.require (!tickCap.lt value) 6013
  return value.choose tick.negative

@[noinline] def snapshot (r : Ptr) : SolanaM Unit := do
  let price ← load r 154
  let index ← load r 170
  let initial := (← loadU16 r 186).toUInt64
  let maintenance := (← loadU16 r 188).toUInt64
  SolanaM.require (!price.zero && !priceCap.lt price && !priceCap.lt index.abs &&
    maintenance < 10000 && maintenance <= initial && initial <= 10000) 6013
  SolanaM.require (price.dust % 1000000 == 0) 6013

@[noinline] def cell (r : Ptr) : SolanaM Unit := do
  let members := (← loadU32 r 214).toUInt64
  let q ← load r 226
  let n := q.abs
  SolanaM.require (members > 0 && (← loadU64 r 218) != 0 && n.hi == 0 &&
    members <= n.lo && n.lo <= 100000000) 6013

@[noinline] def breach (r : Ptr) : SolanaM Unit := do
  let a ← lower r
  let width ← load r 138
  let y := (← load r 154).sub (← load r 170)
  let price ← load r 154
  let shift := price.times (← loadU16 r 188).toUInt64
  let q ← load r 226
  let loss := Pair.select q.negative ((a.add width).sub y) (y.sub a)
  SolanaM.require (!(shift.slt (loss.times 10000))) 6013

@[inline] def byQty (x q : Pair) := (x.times q.abs.lo).choose q.negative

@[noinline] def validate (r : Ptr) : SolanaM Unit := do
  let lowerBound ← lower r
  let upperBound := lowerBound.add (← load r 138)
  let q ← load r 226
  let a := byQty lowerBound q
  let b := byQty upperBound q
  let w ← load r 242
  SolanaM.require (if q.negative then b.slt w && !(a.slt w) else !(w.slt a) && w.slt b) 6013
  let mark := byQty ((← load r 154).sub (← load r 170)) q
  let equity := mark.sub w
  SolanaM.require (equity.same (← load r 338)) 6013
  let lo := mark.sub (Pair.select q.negative a b)
  let hi := mark.sub (Pair.select q.negative b a)
  let c ← load r 306
  let d ← load r 354
  SolanaM.require (c.limited && d.limited) 6013
  if !lo.negative then
    SolanaM.require (d.zero && c.same equity) 6013
  else if hi.negative || hi.zero then
    SolanaM.require (c.zero && d.same equity.neg) 6013
  else
    SolanaM.require (d.same lo.neg) 6013
    let bound := equity.add d
    SolanaM.require (c.same (Pair.select (hi.lt bound) hi bound)) 6013
  let drawn := units (← loadU64 r 298)
  let reserved := Pair.select (!lo.negative || hi.negative || hi.zero) (drawn.sub d) drawn
  SolanaM.require ((← load r 322).same reserved) 6013

@[noinline] def reserves (r : Ptr) : SolanaM Unit := do
  let cash ← load r 258
  let pool ← load r 282
  let n ← loadU64 r 298
  let d ← load r 354
  SolanaM.require (cash.limited && pool.limited && n == d.ceiling) 6013
  let total := (cash.add pool).add (units n)
  let reserved := (← load r 306).add (← load r 322)
  SolanaM.require (total.limited && !(total.lt reserved)) 6013

@[noinline] def resume (r g : Ptr) : SolanaM Unit := do
  let remaining ← loadU32 g 42
  let members ← loadU32 r 214
  let signed ← load g 46
  let paid ← load g 62
  let debt ← load g 78
  SolanaM.require (!(← load r 306).lt paid && !(← load r 354).lt debt &&
    remaining <= members && (remaining != members || (paid.zero && debt.zero)) &&
    (remaining != 0 || signed.zero)) 6013
  SolanaM.require ((((← load r 338).sub paid).add debt).same signed) 6013

@[noinline] def active (r g : Ptr) : SolanaM Unit := do
  snapshot r
  cell r
  breach r
  validate r
  reserves r
  resume r g

end Program.ReceiptFinalInterval
