import CohortCloseTerms

namespace Program.CohortCloseFunds
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load units)
open CohortCloseTerms (total held)

@[inline] def draw (m i mint a v w j tok risk pool n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 (dataPtr j) 140) < 0x8000000000000000) 6013
  let charged ← FlatDefaultPlan.budget risk (dataPtr i) (dataPtr v) (dataPtr j) n
  FlatDefaultPlan.capacity pool (dataPtr j) (dataPtr w) n
  let source ← loadU64 (dataPtr v) 64
  let custody ← loadU64 (dataPtr w) 64
  FlatDefault.pay m i mint a v w tok n
  FlatDefault.balances v w (source-n) (custody+n)
  FlatDefault.room (dataPtr i) (dataPtr j) n 0 0 0
  FlatDefault.charge (dataPtr j) (← loadU64 risk 197) charged (← loadU64 (dataPtr j) 132)
  FlatDefault.totals (dataPtr j) n 0 0 0
  storeU64 (dataPtr i) 76 ((← loadU64 (dataPtr i) 76)-n)
  FlatDefault.step (dataPtr i) 84

@[noinline] def prepared (r l w : Ptr) : SolanaM Ptr := do
  let allocated ← SweepFees.total l
  SolanaM.require (allocated <= (← loadU64 w 64)) 6013
  let active ← loadU64 r 274
  Tick.backed (r+214) active
  SolanaM.require (active <= (← loadU64 l 44)) 6013
  return allocated

@[noinline] def post (r l w pool allocated : Ptr) : SolanaM Unit := do
  let active ← loadU64 r 274
  let n ← loadU64 r 298
  SolanaM.require (allocated+n <= Cash.cap && allocated+n <= (← loadU64 w 64)) 6013
  storeU64 l 44 ((← loadU64 l 44)-active)
  storeU64 l 60 ((← loadU64 l 60)+active+n)
  Owner.bump l 68
  let available := (← total r).sub (← held r)
  available.store pool 48
  Owner.bump pool 80

@[inline] def settle (m i mint a v l w j tok risk pool page r : Ptr) : SolanaM Unit := do
  let allocated ← prepared r l (dataPtr w)
  let n ← loadU64 r 298
  if n != 0 then draw m i mint a v w j tok risk pool n
  CohortCloseSource.retire page r
  post r l (dataPtr w) pool allocated

end Program.CohortCloseFunds
