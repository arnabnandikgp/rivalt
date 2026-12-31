import PlacementChosen

namespace Program.PlacementBufferFrame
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
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}
open PlacementPackedTrailer (rev answer trailer)
open PlacementPackedCheck (step check)
open CollectMask (Tracked)

def depth (msg : Bytes) := if rev msg = 0 then 96 else 40

theorem total (msg : Bytes) :
    792 + depth msg = PlacementPackedDecision.scratch msg := by
  unfold depth PlacementPackedDecision.scratch
  split <;> rfl

/-- Preserve the clock itself, which lives below all serialized accounts. -/
theorem keep (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792)
    (room : 888 ≤ s.stackSp.toNat) (tail : Tail xs keys)
    (ok : step s t p xs len = .ok mask v) :
    Frame t v (depth (BankWire.message s p xs len)) ∧
      ∃ prior, Tracked mask (rest s p xs) prior := by
  have alloc := PlacementBranchStart.frame (s:=t) (by have := fr.level;omega)
  by_cases eq : rev (BankWire.message s p xs len) = 0
  · rw [depth,ite_eq_left eq]
    cases result : answer s t p xs len with
    | none =>
      obtain ⟨_,_,no⟩ := PlacementPackedCheck.missing h ready fr room eq result
      rw [no] at ok
      contradiction
    | some pair =>
      obtain ⟨k,b⟩ := pair
      have space : (buffer t).toNat+33 ≤ t.stackSp.toNat := by
        have a := alloc.level
        change (buffer t).toNat+40 = _ at a
        omega
      have base := compose fr alloc
      obtain ⟨z,op,key,_,f⟩ := PlacementLegacyFind.returned alloc
        (by have := base.level;omega) space result
      have done := compose fr f
      rw [step,PlacementPackedCheck.check,bind (trailer h ready base).1,eq,beq_self_eq_true,ite_eq_left rfl,
        bind op,bind (trailer h ready done).2] at ok
      obtain ⟨_,_,marks,same⟩ := (PlacementBankWitness.creation ready tail h done key).mp ok
      subst v
      exact ⟨f,[k],marks⟩
  · rw [depth,ite_eq_right eq]
    rw [PlacementPackedCheck.replace h ready fr room eq] at ok
    cases ok
    exact ⟨alloc,[],CollectTracked.empty _⟩

end Program.PlacementBufferFrame
