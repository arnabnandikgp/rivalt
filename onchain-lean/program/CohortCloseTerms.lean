import CohortCloseSource

namespace Program.CohortCloseTerms
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load small units priceCap)
open ReceiptFinalInterval (byQty)

@[noinline] def limits (r : Ptr) : SolanaM Unit := do
  let width ← load r 138
  let q ← load r 226
  let n := q.abs
  SolanaM.require (q.negative == ((← loadU8 r 80) == 1)) 6039
  SolanaM.require (!width.zero && !priceCap.lt width && (← loadU64 r 218) != 0 &&
    n.hi == 0 && n.lo <= 100000000 && (← loadU32 r 214).toUInt64 <= n.lo) 6011

@[noinline] def quote (r : Ptr) : SolanaM Unit := do
  let lower ← ReceiptFinalInterval.lower r
  let upper := lower.add (← load r 138)
  let q ← load r 226
  let y := (← load r 154).sub (← load r 170)
  let worst := Pair.select q.negative (upper.sub y) (y.sub lower)
  let margin := (← load r 154).times (← loadU16 r 188).toUInt64
  SolanaM.require (!(margin.slt (worst.times 10000))) 6039
  let a := byQty lower q
  let b := byQty upper q
  let w ← load r 242
  SolanaM.require (if q.negative then b.slt w && !(a.slt w) else !(w.slt a) && w.slt b) 6011
  let mark := byQty y q
  let equity := mark.sub w
  let lo := mark.sub (Pair.select q.negative a b)
  let hi := mark.sub (Pair.select q.negative b a)
  let low := !lo.negative
  let high := hi.negative || hi.zero
  let mixed := equity.sub lo
  let c := Pair.select low equity (Pair.select high (small 0) (Pair.select (hi.lt mixed) hi mixed))
  let d := Pair.select low (small 0) (Pair.select high equity.neg lo.neg)
  SolanaM.require (c.limited && d.limited) 6011
  c.store r 306
  equity.store r 338
  d.store r 354
  let draw := d.ceiling
  storeU64 r 298 draw
  let held := Pair.select (low || high) ((units draw).sub d) (units draw)
  held.store r 322

@[inline] def total (r : Ptr) : SolanaM Pair := do
  return ((← load r 258).add (← load r 282)).add (units (← loadU64 r 298))

@[inline] def held (r : Ptr) : SolanaM Pair := do
  return (← load r 306).add (← load r 322)

@[noinline] def reserve (r i pool : Ptr) : SolanaM Unit := do
  memcpy (r+282) (pool+48) 16
  let n ← loadU64 r 298
  let funded ← loadU64 i 76
  SolanaM.require ((← load r 258).limited && (← load r 282).limited && funded <= Cash.cap) 6011
  SolanaM.require (n <= funded) 6037
  let all ← total r
  SolanaM.require (!(all.lt (← held r))) 6035
  SolanaM.require all.limited 6011

@[noinline] def commit (r g i pool : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 r 266) < 0x8000000000000000) 6010
  SolanaM.require ((← loadU64 pool 56) < 0x8000000000000000) 6013
  limits r
  quote r
  reserve r i pool
  memcpy (g+42) (r+214) 4
  memcpy (g+46) (r+338) 16
  storeU64 g 95 1
  ReceiptFinalInterval.active r g

end Program.CohortCloseTerms
