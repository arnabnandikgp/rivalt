import PageOrderRequest

/-! Remaining-account lookup after the optional legacy witness. The
caller supplies a distinct table of original data accounts. -/
namespace Program.PlacementExtras
open LeanSVM

@[noinline] def position (acc pid : Ptr) : SolanaM Unit := do
  requireWritable acc 6028
  requireKeyEq (AccountView.ownerPtr acc) pid 6004
  SolanaM.require ((← AccountView.dataLen acc) == 157) 6004
  let ip := AccountView.dataPtr acc
  SolanaM.require ((← loadU64 ip 0) == 0x3e53b672c047a967) 6004
  SolanaM.require ((← loadU8 ip 8) == 7) 6023

@[noinline] def index (first n key pid : Ptr) : SolanaM Ptr := do
  let left ← Collect.seek first key n
  SolanaM.require (left != 0 && left <= n) 6023
  let i := n-left
  let acc ← Input.skipAccounts first i
  position acc pid
  return i

@[noinline] def consume (first n record pid used : Ptr) : SolanaM Ptr := do
  let i ← index first n (record+10) pid
  return used ||| (1 <<< i)

@[inline] def complete (n used : Ptr) : Bool :=
  used == (if n == 64 then (0xffffffffffffffff : Ptr) else ((1 : Ptr) <<< n) - 1)

end Program.PlacementExtras
