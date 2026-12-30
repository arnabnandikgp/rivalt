import OwnerEvents
import Venue.OwnerBook

/-! Canonical attachment, including the first error and the committed view.
The transaction model discards a failed instruction's scratch memory.
The trace is checked on the actual result, before that projection. -/
namespace Program.OwnerReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire
open OwnerAdmission OwnerErrors OwnerEvents

def visible (s : SvmState) (step : SvmStep Unit) : SvmState :=
  match step with
  | .ok _ post => post
  | .err _ _ => s

def Matches (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Runtime)
    (now : RiskWire.Clock) (o m a : Raw) (step : SvmStep Unit) : Prop :=
  let image := visible s step
  let host := OwnerContract.receipt r now ix [o,m,a]
  observed step = traceOf s ∧
  reason step = OwnerFault.first (OwnerFault.checks r now ix [o,m,a]) ∧
  match step with
  | .err _ _ =>
    host = (false,[o,m,a],[]) ∧ image = s
  | .ok _ _ =>
    ∃ out, host = (true,[o,out,a],[]) ∧
      OwnerOutput.Effects s image (OwnerEntry.parent p xs) out ∧
      OwnerBook.Preserved [o,m,a] [o,out,a] ∧
      (Membership.slots out).Perm (Membership.fresh (target a) :: Membership.slots m) ∧
      (Membership.slots out).Pairwise Membership.before ∧
      ((Membership.slots out).map Prod.fst).Nodup ∧ read out.data 150 4 ≤ 16 ∧
      word out (154 + 96 * read out.data 150 4) = 0

theorem agrees {s t u : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (base : Canonical s t u p xs) (now : RiskWire.Clock) :
    Matches s p xs r now o m a (Owner.entry p s) := by
  refine ⟨silent link base,?_,?_⟩
  · simp only [OwnerFault.checks,ix,beq_self_eq_true,ite_true]
    exact run link base
  · cases step : Owner.entry p s with
    | err code scratch =>
      exact ⟨(rollback link base now step).2,rfl⟩
    | ok val post =>
      cases val
      obtain ⟨out,contract,image⟩ := acceptedImage link step
      have decision := (OwnerContract.attach_iff r now o m a ([o,out,a],[])).mpr contract
      have account := OwnerBook.conserved (by
        intro o' m' a' eq
        cases eq
        exact link.sorted) decision
      have shape := SlotWire.readback link.size link.sorted ((specification ..).mp contract).2
      refine ⟨out,?_,image,account,shape⟩
      unfold OwnerContract.receipt ix
      rw [decision]
      rfl

end Program.OwnerReceipt
