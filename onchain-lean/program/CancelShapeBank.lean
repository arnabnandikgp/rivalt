import CancelShape
import BankLayout

namespace Program.CancelShapeBank
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CancelShape (Format revision id)
open OwnerPair (message)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {packed : Bool} {code : UInt64}

/-! The instruction image is after all original and compact slots.
The signed length spans every trailing byte before the program ID. -/
variable (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
include wire low

theorem complete :
    CancelShape.decode (message p xs) len s = .ok packed t ↔
      Format (BankWire.message s p xs len) packed ∧ t = s :=
  CancelShape.complete (BankLayout.instruction wire low).2.1 (BankWire.length ..).symm

theorem refused :
    CancelShape.decode (message p xs) len s = .err code t ↔
      (∀ b, ¬ Format (BankWire.message s p xs len) b) ∧ code = Err.invalidInstructionData ∧ t = s :=
  CancelShape.refused (BankLayout.instruction wire low).2.1 (BankWire.length ..).symm

theorem fields (fmt : Format (BankWire.message s p xs len) packed) :
    loadU64 (message p xs) 8 s = .ok (revision (BankWire.message s p xs len)) s ∧
    (packed = true → loadU64 (message p xs) 16 s = .ok (id (BankWire.message s p xs len)) s) := by
  have im := (BankLayout.instruction wire low).2.1
  refine ⟨CancelShape.readRevision im fmt,?_⟩
  intro yes
  subst packed
  exact CancelShape.readId im fmt

end Program.CancelShapeBank
