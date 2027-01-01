import CancelRightsRead
import CancelRightsTime

/-! Branch selection only. An active order and the other account checks
are the caller's responsibility. A keeper must still prove a current
maintenance breach and, for cross margin, a live session. -/
namespace Program.CancelRightsBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankMandate (active decodeAt)
open CancelRightsTime (due)
open CancelRightsRead (allowed)
open CollectSequence (bind)
variable {s : SvmState} {x m p slot now : Ptr} {ma row : Raw} {actor : Key}
    {corrected : Bool} {j n : Nat} {time : Int}

def needs (corrected : Bool) (ma : Raw) (actor : Key) (row : Raw) (j n : Nat) (time : Int) :=
  !(allowed corrected ma actor time) && !(due row j n time)

theorem required :
    needs corrected ma actor row j n time = true ↔
      actor ≠ key ma 42 ∧ ¬active (decodeAt ma.data 109) actor time (if corrected then 2 else 1) ∧
      n < read row.data (j+181) 8 ∧ time < RiskWire.signed row.data (j+189) 8 := by
  rw [needs,Bool.and_eq_true,Bool.not_eq_true',Bool.not_eq_true',CancelRightsTime.future,
    Bool.eq_false_iff,ne_eq,CancelRightsRead.direct,not_or,and_assoc]

theorem bypass :
    needs corrected ma actor row j n time = false ↔
      (actor = key ma 42 ∨ active (decodeAt ma.data 109) actor time (if corrected then 2 else 1)) ∨
      read row.data (j+181) 8 ≤ n ∨ RiskWire.signed row.data (j+189) 8 ≤ time := by
  simp only [needs,Bool.and_eq_false_iff,Bool.not_eq_false',CancelRightsRead.direct,
    due,decide_eq_true_eq]

/-- A lapsed delegate needs keeper checks on a live order even at the
exact instant of mandate expiry. The owner remains independent. -/
theorem lapsed (other : actor ≠ key ma 42)
    (old : RiskWire.signed ma.data 141 8 ≤ time) (live : due row j n time = false) :
    needs corrected ma actor row j n time = true :=
  required.mpr ⟨other,BankMandate.disabled (Or.inr (Or.inl old)),CancelRightsTime.future.mp live⟩

theorem delegated (other : actor ≠ key ma 42) (named : actor = key ma 109)
    (valid : time < RiskWire.signed ma.data 141 8) (live : due row j n time = false) :
    needs corrected ma actor row j n time = false ↔
      byte ma 149 &&& (if corrected then 2 else 1) ≠ 0 := by
  rw [named] at other ⊢
  simp [needs,allowed,other,valid,live]

/-- Recombine the two read-only decisions for the same input image.
Slot loading and the active-order guard intervene in the handler. -/
theorem selected (signer : AccountImage.KeyAt s x actor)
    (mi : BytesAt s m ma.data) (wide : 150 ≤ ma.data.length)
    (im : BytesAt s p row.data) (room : j+197 ≤ row.data.length) :
    (CancelRights.expired (PackedBytes.atOffset p j) slot now >>=
      CancelRights.keeper corrected x m now) s =
        .ok (needs corrected ma actor row j slot.toNat now.toBitVec.toInt) s := by
  rw [bind (CancelRightsTime.readRow im room),CancelRightsRead.branch signer mi wide]
  rfl

end Program.CancelRightsBranch
