import LaneEndResidual
import PlacementAddresses
import Collect

/-! Shared isolated account selection for both cancellation encodings.
The input already names a cross-checked listing and execution record.
The caller checks duplicate witnesses and later validates the old
financial contribution and its tick membership. -/
namespace Program.CancelIsolated
open LeanSVM

@[inline] def index (first n record : Ptr) : SolanaM Ptr := do
  let left ← Collect.seek first (record+10) n
  SolanaM.require (left != 0 && left <= n) 6023
  return n-left

@[inline] def header (acc pid : Ptr) : SolanaM Ptr := do
  requireWritable acc 6028
  LaneEndResidual.read acc pid 157 0x3e53b672c047a967

@[noinline] def identity (margin listing ip : Ptr) : SolanaM Unit := do
  let parent ← pubkeyEq (ip+10) margin
  SolanaM.require ((← loadU8 ip 8) == 7 && (← loadU8 ip 44) == 0 &&
    parent && (← loadU32 ip 53) == (← loadU32 listing 42)) 6023

@[inline] def orders (record ip : Ptr) : SolanaM Unit := do
  SolanaM.require (((← loadU8 record 81) == 2) == ((← loadU32 ip 145) != 0)) 6023

@[noinline] def check (acc margin record listing pid : Ptr) : SolanaM Unit := do
  let ip ← header acc pid
  identity margin listing ip
  PlacementAddresses.isolated pid margin ip (AccountView.keyPtr acc)
  orders record ip

@[inline] def load (first n margin record listing pid : Ptr) : SolanaM Ptr := do
  let i ← index first n record
  let acc ← Input.skipAccounts first i
  check acc margin record listing pid
  return i

end Program.CancelIsolated
