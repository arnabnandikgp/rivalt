import Fund

/-! The owner or a live delegate can cancel directly. Both encodings use
the selected order row's fixed expiry fields before its candidate list.
Other live cancellations must proceed to the separate keeper checks. -/
namespace Program.CancelRights
open LeanSVM Owner

/-- The pinned handler uses trade authority. The isolated F028 change
uses cancellation authority. The caller checks the margin and signer. -/
@[noinline] def authorized (corrected : Bool) (signer ma now : Ptr) : SolanaM Bool := do
  let owner ← pubkeyEq signer (ma+42)
  let delegate ← pubkeyEq signer (ma+109)
  let expiry ← loadU64 ma 141
  let flags ← loadU8 ma 149
  let mask : UInt8 := if corrected then 2 else 1
  return owner || (delegate && (flags &&& mask) != 0 && Fund.signedLess now expiry)

/-- Slot is unsigned. Both time words are signed Unix timestamps. -/
@[noinline] def expired (row slot now : Ptr) : SolanaM Bool := do
  let untilSlot ← loadU64 row 181
  let untilTime ← loadU64 row 189
  return untilSlot <= slot || !(Fund.signedLess now untilTime)

/-- Called after loading the slot and checking the order is active.
A true result selects the keeper path, without deciding its outcome. -/
@[noinline] def keeper (corrected : Bool) (signer ma now : Ptr) (expired : Bool) : SolanaM Bool := do
  let direct ← authorized corrected signer ma now
  return !direct && !expired

end Program.CancelRights
