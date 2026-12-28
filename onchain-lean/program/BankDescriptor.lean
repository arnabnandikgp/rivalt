import BankObserved

namespace Program.BankDescriptor
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved

variable (h : BankObserved.Input s p xs len) (member : i < xs.length)
include h member

theorem valid : ValidAccSlot s (accPtr p xs i) (descriptor xs i) := by
  have id := (List.getElem?_eq_some_iff.mp (BankTable.member member)).choose_spec
  rw [← id]
  exact h.wire.slotsValid i member

theorem original (f : Frame s t used)
    (marker : t.mem (accPtr p xs i) = ABI.nonDupMarker) :
    (descriptor xs i).isDup = false := by
  have start := h.wire.accPtr_toNat (Nat.le_of_lt member)
  have := h.low
  have := h.wire.aboveAccLo
  rw [f.keep _ (by omega)] at marker
  exact BankShape.original (valid h member) marker

theorem passed (f : Frame s t used)
    (check : Checked t (accPtr p xs i) (OwnerPair.program p xs len) width) :
    Field xs i width.toNat (receiver s p xs len) := by
  have first := original h member f check.marker
  have view := BankLayout.slot h.wire (BankTable.member member) first
  have hi := view.2.1
  have endAt := view.2.2.2.2
  have full := BankFrame.header view.1 first
    (fun x low _ => f.keep x (Nat.le_trans h.low (Nat.le_trans hi low))) (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at full
  have id := (BankLayout.instruction h.wire h.low).2.2
  have same := (AccountImage.keyEq (keyAfter id f).bytes.data id.bytes.data).mpr rfl
  exact ⟨first,congrArg UInt64.toNat (full.2.2.2.2.2.2.2.1.symm.trans check.size),
    full.2.2.2.2.2.1.symm.trans (check.owner.trans same)⟩

end Program.BankDescriptor
