import PlacementPackedCheck

namespace Program.PlacementPackedDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementPackedTrailer
open PlacementPackedCheck (step Allowed)
open PlacementBankTail (Tail)

def scratch (msg : Bytes) := if rev msg = 0 then 888 else 832

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792)
    (room : 888 ≤ s.stackSp.toNat) (tail : Tail xs keys)
    (service : Service s t p xs len e)
include h ready fr room tail service

theorem decision :
    ((∃ u, step s t p xs len = .ok mask u) ↔
      Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask) ∧
    (∀ u, step s t p xs len = .ok mask u → Frame s u (scratch (BankWire.message s p xs len))) := by
  by_cases eq : rev (BankWire.message s p xs len) = 0
  · rw [scratch,Allowed,ite_eq_left eq,ite_eq_left eq]
    cases answerEq : answer s t p xs len with
    | none =>
      obtain ⟨_,_,failed⟩ := PlacementPackedCheck.missing h ready fr room eq answerEq
      rw [service eq] at answerEq
      simp [failed,answerEq]
    | some pair =>
      obtain ⟨k,b⟩ := pair
      obtain ⟨v,frame,key,op⟩ := PlacementPackedCheck.found h ready fr room eq answerEq
      rw [service eq] at answerEq
      rw [op]
      simp only [PlacementBankWitness.creation ready tail h frame key,answerEq,Option.some.injEq,
        Prod.mk.injEq]
      refine ⟨⟨?_,?_⟩,?_⟩
      · rintro ⟨_,epoch,no,seen,_⟩
        exact ⟨k,b,⟨rfl,rfl⟩,epoch,no,seen⟩
      · rintro ⟨_,_,⟨rfl,rfl⟩,epoch,no,seen⟩
        exact ⟨v,epoch,no,seen,rfl⟩
      · rintro _ ⟨_,_,_,rfl⟩
        exact frame
  · rw [scratch,Allowed,ite_eq_right eq,ite_eq_right eq,PlacementPackedCheck.replace h ready fr room eq]
    refine ⟨⟨?_,?_⟩,?_⟩
    · rintro ⟨_,op⟩
      exact (SvmStep.ok.inj op).1.symm
    · rintro rfl
      exact ⟨_,rfl⟩
    · intro u op
      cases op
      exact PlacementPackedCheck.first fr room

end Program.PlacementPackedDecision
