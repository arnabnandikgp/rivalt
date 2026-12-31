import PlacementBudget

/-! Order placement does not settle debts. A positive marked claim
can absorb adverse execution on that same leg but cannot fund a hold.
Prices come in external quanta and account coefficients in index ticks.
The last two 16-byte cells of the 96-byte buffer are temporaries. -/
namespace Program.PlacementTotals
open LeanSVM

@[inline] def marked (dst index size price : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.product dst price 1000000
  Wide.sub dst dst index
  Wide.times dst dst size
  if short then Wide.negate dst dst

@[noinline] def claim (dst slot snapshot size price : Ptr) (short : Bool) : SolanaM Unit := do
  marked dst (snapshot+181) size price short
  Wide.sub dst dst (slot+12)
  Wide.add dst dst (slot+44)
  Wide.add dst dst (slot+60)
  Wide.add dst dst (slot+28)

@[inline] def weighted (dst size price rate : Ptr) : SolanaM Unit := do
  Wide.product dst size price
  Wide.times dst dst rate

@[inline] def loss (dst amount : Ptr) : SolanaM Unit := do
  if ← Wide.sign amount then Wide.sub dst dst amount

@[inline] def deduct (dst amount : Ptr) : SolanaM Unit := do
  if ← Wide.less dst amount then Wide.set dst 0 0
  else Wide.sub dst dst amount

@[noinline] def adverse (dst amount qty price limit : Ptr) (buy : Bool) : SolanaM Unit := do
  Wide.product dst qty (PlacementCost.gap price limit buy)
  Wide.times dst dst 1000000
  if !(← Wide.sign amount) then deduct dst amount

@[inline] def start (p : Ptr) : SolanaM Unit := do
  Wide.set p 0 0
  Wide.set (p+48) 0 0

@[inline] def append (p slot snapshot size price rate : Ptr) (short : Bool) : SolanaM Unit := do
  weighted (p+80) size price rate
  Wide.add p p (p+80)
  claim (p+64) slot snapshot size price short
  loss (p+48) (p+64)

@[inline] def update (p next price rate : Ptr) : SolanaM Unit := do
  weighted (p+16) next price rate
  Wide.add (p+16) p (p+16)

@[inline] def finish (p qty price limit fraction : Ptr) (buy : Bool) : SolanaM Unit := do
  adverse (p+32) (p+64) qty price limit buy
  if fraction != 0 then
    Wide.set (p+80) fraction 0
    deduct (p+48) (p+80)

end Program.PlacementTotals
