import CancelKeeperWalk
import TradeSnapshot

/-! Resolve all current snapshots before deciding deficit. The mask is indexed
by the original account order. Restricted markets retain a current price. -/
namespace Program.CrossDeficitPortfolio
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr isExecutable dataLen)

def reserved (slot n total : Ptr) : SolanaM Ptr := do
  if _h : n = 0 then return total
  else
    let x ← loadU64 slot 84
    SolanaM.require (x+total >= total) 6012
    reserved (slot+96) (n-1) (x+total)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun z => _h (UInt64.toNat_inj.mp (by rw [z];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def obligations (ma count : Ptr) : SolanaM Unit := do
  SolanaM.require (count <= 16) 6012
  let total ← reserved (ma+154) count 0
  SolanaM.require (total == (← loadU64 ma 91)) 6012

@[noinline] def witness (acc pid size tag : Ptr) : SolanaM Unit := do
  requireKeyEq (ownerPtr acc) pid 6004
  SolanaM.require (!(← isExecutable acc) && (← dataLen acc) == size &&
    (← loadU64 (dataPtr acc) 0) == tag) 6004

@[noinline] def riskAccount (ctx slot : Ptr) : SolanaM Ptr := do
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 64
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  seed buf 0 (buf+48) 9
  seed buf 16 (dataPtr d+10) 2
  seed buf 32 slot 4
  Collect.lookup ctx buf 3

@[noinline] def snapshot (ctx slot : Ptr) : SolanaM Ptr := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 104
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 slot 4
  check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  let state ← Collect.lookup ctx buf 2
  let risk ← riskAccount ctx slot
  witness state pid 51 0xc2a4605fd77b7d00
  witness risk pid 243 0x0daa795200b17e82
  let st := dataPtr state
  let a := dataPtr risk
  SolanaM.require ((← loadU8 a 242) <= 1) 6004
  SolanaM.require ((← loadU8 st 8) == 7) 6027
  requireKeyEq (st+10) (buf+64) 6027
  requireKeyEq (a+11) (keyPtr d) 6027
  requireKeyEq (a+43) (buf+64) 6027
  SolanaM.require ((← loadU32 a 75) == (← loadU32 slot 0)) 6027
  TradeSnapshot.verify st a (← loadU64 ctx 40) (← loadU64 ctx 72)
  return a

@[noinline] def visit (ctx ma i : Ptr) : SolanaM Unit := do
  let pos ← inputAddr (PlacementInsert.ptr ma i) 96
  let risk ← snapshot ctx pos
  let _ ← CancelKeeperRow.add (ctx+160) pos risk false
  if i > 0 then
    if (← loadU32 (pos-96) 0) >= (← loadU32 pos 0) then storeU64 ctx 16 1

@[noinline] def group (ctx ma count i : Ptr) : SolanaM Unit := do
  if count <= i then return ()
  visit ctx ma i
  if count <= i+1 then return ()
  visit ctx ma (i+1)
  if count <= i+2 then return ()
  visit ctx ma (i+2)
  if count <= i+3 then return ()
  visit ctx ma (i+3)

@[noinline] def read (ctx domain pid first n ma count : Ptr) : SolanaM Unit := do
  obligations ma count
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  PlacementMarkets.setup ctx domain pid first n clock
  let cash ← loadU64 ma 83
  CancelKeeperTotals.start (ctx+160) cash
  group ctx ma count 0
  group ctx ma count 4
  group ctx ma count 8
  group ctx ma count 12
  SolanaM.require (cash <= 1000000000000000 && (← loadU64 ma 91) <= cash &&
    (← loadU64 ctx 16) == 0) 6027

end Program.CrossDeficitPortfolio
