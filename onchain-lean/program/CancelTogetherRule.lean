import CancelTogetherBound

namespace Program.CancelTogetherRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelIsolatedIndex (count)
open CancelEntryReached (Reached)
open CancelWalkBank (book)
open CancelWalkSigned (allowed)
open CancelClockService (slot)
open CancelCrossPathInput (selected)
variable {s t u : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
variable {i : Nat} {corrected : Bool}

/-- Reconstruct the keeper context from the signed bank and the fixed
scratch depth. No successful computation or reply appears in this rule. -/
def snapshot (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) : CollectRows.Book :=
  let y := rows s p xs
  let c := CashDecoded.context ⟨y.actor,y.dom,y.ma,y.dom,y.dom,y.dom,y.dom,y.dom,y.dom⟩
  ⟨UInt64.ofNat (s.stackSp.toNat-600)-256,dataPtr (accPtr p xs 4),e,c,y.ma,
    CancelIsolatedIndex.rest s p xs,dir,map⟩

def policy (corrected : Bool) (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  let y := rows s p xs
  (if CancelRightsBranch.needs corrected y.ma y.actor.account.key y.order 0 e.clock.slot e.clock.time
    then CancelWalkCheck.answer (snapshot s p xs e dir map) = some true else count xs = 0) ∧
  ∃ i, selected y.ma y.exec y.order i ∧ CancelCrossReleaseRule.eligible y.ma y.exec y.order i
    (CancelShape.revision (BankWire.message s p xs len)) true

variable (got : Reached s t u p len height tail xs e false)
include got

theorem read :
    book s u p xs e dir map = snapshot s p xs e dir map := by
  have level : (stamp u).stackSp.toNat+600 = s.stackSp.toNat := got.fixed.bank.frame.level
  have eq : s.stackSp.toNat-600 = (stamp u).stackSp.toNat := by omega
  unfold book snapshot PlacementIndividualSetup.base
  rw [eq,UInt64.ofNat_toNat]

theorem exactRule :
    allowed corrected s u p len xs e dir map ↔ policy corrected s p len xs e dir map := by
  unfold allowed CancelCrossPathRule.Accept policy
  dsimp only
  rw [got.fixed.slotValue,got.fixed.timeValue,read got]

end Program.CancelTogetherRule
