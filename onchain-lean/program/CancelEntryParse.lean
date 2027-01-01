import CancelEntryRoute
import GovernRole

namespace Program.CancelEntryParse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}
open CancelClockLookup (lookup number addr order)
open CancelEntryDispatch (markers start)
open CancelIsolatedIndex (count)
open CancelClockService (slot now)
open MakerClock (ptr stamp)
open CancelEntryRoute (direct afterGate handoff)
open CancelEntry (run)
open MakerRoute (num countEq)

def body (corrected : Bool) (p len height : Ptr) (xs : List SerializedAccSpec) :
    SolanaM Unit := do
  let packed ← CancelShape.decode (OwnerPair.message p xs) len
  headers p len xs
  let _ ← markers p height xs packed
  afterGate corrected packed p len xs

theorem associate :
    body corrected p len height xs s =
      (start p len height xs >>= fun b => afterGate corrected b p len xs) s := by
  simp only [body,start,GovernRole.assoc]
  rfl

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem few (small : xs.length < 7) :
    run corrected p height s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr small
  rw [CancelEntry.run,bind (num wire),decide_eq_false no]
  rfl

theorem parse (many : 7 ≤ xs.length) :
    run corrected p height s =
      (start p len height xs >>= fun b => afterGate corrected b p len xs) s := by
  rw [CancelEntry.run,bind (num wire),bind (CancelDispatchRoute.enough wire many),
    bind (wire.parse7_valid many),← associate]
  dsimp only [CancelEntry.request,body]
  apply congrArg (fun k : Bool → SolanaM Unit =>
    (CancelShape.decode (afterAccsPtr p xs+8) len >>= k) s)
  funext b
  cases b <;> rfl

end Program.CancelEntryParse
