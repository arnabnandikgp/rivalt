import CancelDispatch
import CancelGateQuiet
import CancelShapeBank

namespace Program.CancelDispatchRoute
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open GovernInput (Frame)
open CancelShape (Format)
open CancelDispatch (request run)
open CollectSequence (bind refused)
open MakerRoute (num countEq)
variable {s t u : SvmState} {p len height code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool}

def body (p len height : Ptr) (xs : List SerializedAccSpec) : SolanaM Bool := do
  let packed ← CancelShape.decode (OwnerPair.message p xs) len
  CancelGateInput.run p len height xs packed
  return packed

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem few (small : xs.length < 7) (height : Ptr) :
    run p height s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr small
  rw [run,bind (num wire),decide_eq_false no]
  rfl

theorem enough (many : 7 ≤ xs.length) :
    SolanaM.require (decide (UInt64.ofNat xs.length ≥ 7)) Err.notEnoughAccountKeys s = .ok () s := by
  rw [require_ok_iff,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
  exact ⟨many,rfl⟩

theorem route (many : 7 ≤ xs.length) (height : Ptr) :
    run p height s = body p len height xs s := by
  rw [run,bind (num wire),bind (enough wire many),bind (wire.parse7_valid many)]
  rfl

variable (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
include low

theorem invalid (many : 7 ≤ xs.length)
    (bad : ∀ b, ¬ Format (BankWire.message s p xs len) b) (height : Ptr) :
    run p height s = .err Err.invalidInstructionData s := by
  have no := (CancelShapeBank.refused wire low).mpr ⟨bad,rfl,rfl⟩
  rw [route wire many,body,refused no]

theorem selected (many : 7 ≤ xs.length) (fmt : Format (BankWire.message s p xs len) packed)
    (height : Ptr) :
    run p height s =
      (CancelGateInput.run p len height xs packed >>= fun _ => pure packed) s := by
  have yes := (CancelShapeBank.complete wire low).mpr ⟨fmt,rfl⟩
  rw [route wire many,body,bind yes]

theorem accepted :
    run p height s = .ok packed t ↔ 7 ≤ xs.length ∧
      Format (BankWire.message s p xs len) packed ∧
      CancelGateInput.run p len height xs packed s = .ok () t := by
  by_cases many : 7 ≤ xs.length
  · rw [route wire many,body,bind_ok_iff,and_iff_right many]
    constructor
    · rintro ⟨b,u,read,tail⟩
      obtain ⟨fmt,eq⟩ := (CancelShapeBank.complete wire low).mp read
      subst u
      rw [bind_ok_iff,OwnerContext.one] at tail
      obtain ⟨v,ok,last⟩ := tail
      obtain ⟨rfl,rfl⟩ := (pure_ok_iff ..).mp last
      exact ⟨fmt,ok⟩
    · rintro ⟨fmt,ok⟩
      exact ⟨packed,s,(CancelShapeBank.complete wire low).mpr ⟨fmt,rfl⟩,by rw [bind ok];rfl⟩
  · rw [few wire (Nat.lt_of_not_ge many)]
    simp [many]

end Program.CancelDispatchRoute
