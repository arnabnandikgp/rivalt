import ReceiptFinalInterval

namespace Program.ReceiptFinalPlan
open LeanSVM Owner
open AccountView (dataPtr keyPtr)
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load units)
open FlatDefaultPlan (scale)

@[noinline] def reconciled (r g j : Ptr) : SolanaM Unit := do
  let prior ← load j 132
  SolanaM.require (!prior.negative) 6013
  SolanaM.require (prior.hi == 0 && prior.lo < scale && (← loadU32 g 42) == 0) 6012
  let due := (units (← loadU64 r 298)).sub (← load g 78)
  SolanaM.require (!(← load r 322).lt due) 6012

@[inline] def release (claim paid reserve due : Pair) :=
  (claim.sub paid).add (reserve.sub due)

@[inline] def refund (due : Pair) (prior : Ptr) :=
  due.atoms + ((due.dust+prior)/scale)

@[inline] def carry (due : Pair) (prior : Ptr) :=
  (due.dust+prior)%scale

@[noinline] def trusted (i w pool n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 pool 56) < 0x8000000000000000 &&
    n <= Cash.cap && (← loadU64 i 76) <= Cash.cap-n && n <= (← loadU64 w 64)) 6013

@[inline] def transfer (d mint v x w tok n : Ptr) : SolanaM Unit := do
  if n != 0 then
    let src ← loadU64 (dataPtr w) 64
    let dst ← loadU64 (dataPtr v) 64
    Cash.pay tok w mint v x n (dataPtr d)
    SolanaM.require (n <= 0xffffffffffffffff-dst) 6013
    FlatDefault.balances v w (dst+n) (src-n)

@[noinline] def room (i j g n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 i 84) != 0xffffffffffffffff &&
    (← loadU64 j 196) != 0xffffffffffffffff) 6010
  FlatDefault.fits (j+164) n 0
  FlatDefault.fits (j+180) (← loadU64 g 78) (← loadU64 g 86)

/-- A refund reduces neither the cumulative draw nor epoch gross. -/
@[noinline] def returned (i j g n dust : Ptr) : SolanaM Unit := do
  storeU64 i 76 ((← loadU64 i 76)+n)
  FlatDefault.step i 84
  storeU64 j 132 dust
  storeU64 j 140 0
  FlatDefault.plus (j+164) n 0
  FlatDefault.plus (j+180) (← loadU64 g 78) (← loadU64 g 86)
  FlatDefault.step j 196

@[noinline] def admit (l pool g n lo hi : Ptr) : SolanaM Unit := do
  SolanaM.require (n <= (← loadU64 l 60)) 6013
  let available ← load pool 48
  SolanaM.require (available.limited && (available.add ⟨lo,hi⟩).limited &&
    (← loadU64 l 68) != 0xffffffffffffffff && (← loadU64 pool 80) != 0xffffffffffffffff &&
    (← loadU64 g 95) != 0xffffffffffffffff) 6010

@[noinline] def write (l pool g n lo hi : Ptr) : SolanaM Unit := do
  storeU64 l 60 ((← loadU64 l 60)-n)
  FlatDefault.step l 68
  FlatDefault.available pool lo hi
  storeU8 g 94 1
  FlatDefault.step g 95

@[inline] def event (d m r v g lo hi n dust : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 256
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 237
  storeU64 e 0 0x09d005c69e196f4e
  storeU8 e 8 7
  memcpy (e+9) (keyPtr d) 32
  memcpy (e+41) (dataPtr m+42) 4
  memcpy (e+45) (keyPtr r) 32
  memcpy (e+77) (keyPtr v) 32
  memcpy (e+109) (dataPtr g+62) 32
  storeU64 e 141 lo
  storeU64 e 149 hi
  storeU64 e 157 n
  storeU64 e 165 dust
  storeU64 e 173 0
  memcpy (e+181) (dataPtr g+95) 8
  storeU64 e 189 0
  storeU64 e 197 0
  let change := (units n).neg
  storeU64 e 205 change.lo
  storeU64 e 213 change.hi
  storeU64 e 221 change.lo
  storeU64 e 229 change.hi
  sysLogData buf 1

end Program.ReceiptFinalPlan
