import BankArity

namespace Program.BankOwner
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! The two owner selectors for arbitrary account counts. The
environment supplies the modeled runtime facts only where needed. -/
variable {xs : List SerializedAccSpec}

structure Environment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) : Prop where
  wire : ValidSerializedInput s p xs len
  runtime : ∀ a d, xs = [a,d] → BankCalls.Context s p a d len r

def Allowed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) : Prop :=
  ∃ a d, xs = [a,d] ∧ BankCalls.Admitted s p a d len r

theorem two (count : xs.length = 2) : ∃ x y, xs = [x,y] := by
  match xs with
  | [x,y] => exact ⟨x,y,rfl⟩
  | [] | [_] | _::_::_::_ => simp at count

variable (h : Environment s p xs len r) (size : 8 ≤ len)
    (request : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag)
include h size request

theorem committed (op : Owner.entry p s = .ok () t) :
    ∃ a d, xs = [a,d] ∧ BankCalls.Admitted s p a d len r ∧ BankReceipt.Receipt s t p a d len r := by
  by_cases count : xs.length = 2
  · obtain ⟨x,y,rfl⟩ := two count
    have pair := h.runtime x y rfl
    exact ⟨x,y,rfl,BankCalls.committed pair op,BankReceipt.readback pair op⟩
  obtain ⟨_,_,err,_⟩ := BankArity.refused h.wire count size request
  rw [err] at op
  contradiction

theorem decision : GovernProof.Success (Owner.entry p s) ↔ Allowed s p xs len r := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨x,y,eq,admit,_⟩ := committed h size request op
    exact ⟨x,y,eq,admit⟩
  · rintro ⟨x,y,eq,admit⟩
    exact (BankCalls.decision (h.runtime x y eq)).mpr admit

theorem refused : ¬ Allowed s p xs len r ↔ BankCount.Refused s p := by
  constructor
  · intro denied
    by_cases count : xs.length = 2
    · obtain ⟨x,y,rfl⟩ := two count
      exact (BankAttempt.refused (h.runtime x y rfl)).mp (fun ok => denied ⟨x,y,rfl,ok⟩)
    exact BankArity.refused h.wire count size request
  rintro ⟨_,_,err,_⟩ ok
  obtain ⟨_,op⟩ := (decision h size request).mpr ok
  rw [err] at op
  contradiction

end Program.BankOwner
