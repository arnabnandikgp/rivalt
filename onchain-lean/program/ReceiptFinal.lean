import ReceiptFinalPlan

namespace Program.ReceiptFinal
open LeanSVM Owner
open AccountView (dataPtr keyPtr nextCursor)
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load units)
open ReceiptFinalPlan (reconciled release refund carry trusted transfer room returned admit write event)

@[inline] def post (d i mint v x w pool j tok g n dust : Ptr) : SolanaM Unit := do
  trusted (dataPtr i) (dataPtr w) (dataPtr pool) n
  transfer d mint v x w tok n
  room (dataPtr i) (dataPtr j) (dataPtr g) n
  returned (dataPtr i) (dataPtr j) (dataPtr g) n dust

@[inline] def finish (d m i mint v l x w pool j tok r g drawn lo hi n dust : Ptr) : SolanaM Unit := do
  let allocated ← SweepFees.total (dataPtr l)
  SolanaM.require (allocated <= (← loadU64 (dataPtr w) 64)) 6013
  if drawn != 0 then post d i mint v x w pool j tok g n dust
  admit (dataPtr l) (dataPtr pool) (dataPtr g) n lo hi
  write (dataPtr l) (dataPtr pool) (dataPtr g) n lo hi
  event d m r v g lo hi n dust

@[inline] def settle (d m i mint v l x w pool j tok r g : Ptr) : SolanaM Unit := do
  ReceiptFinalInterval.active (dataPtr r) (dataPtr g)
  reconciled (dataPtr r) (dataPtr g) (dataPtr j)
  let drawn ← loadU64 (dataPtr r) 298
  let due := (units drawn).sub (← load (dataPtr g) 78)
  let released := release (← load (dataPtr r) 306) (← load (dataPtr g) 62) (← load (dataPtr r) 322) due
  let old ← loadU64 (dataPtr j) 132
  finish d m i mint v l x w pool j tok r g drawn released.lo released.hi (refund due old) (carry due old)

@[noinline] def parse (input pid : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let m ← nextCursor d
  let i ← nextCursor m
  let mint ← nextCursor i
  let a ← nextCursor mint
  let v ← nextCursor a
  let l ← nextCursor v
  let x ← nextCursor l
  let w ← nextCursor x
  let pool ← nextCursor w
  let j ← nextCursor pool
  let tok ← nextCursor j
  let r ← nextCursor tok
  let g ← nextCursor r
  ReceiptFinalAccounts.prepare d m i mint a v l x w pool j tok r g pid
  settle d m i mint v l x w pool j tok r g

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0xac9b40e8beaf2b29) Err.invalidInstructionData
  SolanaM.require (count >= 14) Err.notEnoughAccountKeys
  SolanaM.require (count == 14) 6028
  parse input (after+8+len)

end Program.ReceiptFinal
