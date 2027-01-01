import BackstopRegisterBudget
import LaneStartDebit
import LaneStartPosition

namespace Program.BackstopRegisterDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open LaneEndSigns LaneEndWire LaneEndCredit
variable {s t u : SvmState} {m p n : Ptr} {ma pos : Raw}

open LaneStartDebit
variable (im : OwnerDual.Both s s m p ma.data pos.data)
    (ms : 162 ≤ ma.data.length) (ps : pos.data.length = 157) (empty : read pos.data 45 8 = 0)
include im ms ps empty

theorem receipt :
    (allowed ma n ∧ ∃ t, Owner.move (m+83) (p+45) n s = .ok () t ∧
      OwnerDual.Both s t m p (debit ma n).data (credit pos n).data) ∨
    (¬allowed ma n ∧ Owner.move (m+83) (p+45) n s = .err 6009 s) := by
  have src : s.readU64 (m+83) = word ma 83 := OwnerRead.wordAt im.left 83 (by omega)
  have dst : s.readU64 (p+45) = 0 :=
    (OwnerRead.wordAt im.right 45 (by omega)).trans ((wordZero pos 45).mpr empty)
  have test : Transfer.allowed Custody.limit (word ma 83) 0 n = true ↔ allowed ma n := by
    rw [Transfer.allowed_iff,wordNat,UInt64.toNat_zero,show Custody.limit.toNat = limit by rfl]
    unfold LaneStartDebit.allowed
    omega
  rw [OwnerProof.moveStep,src,dst,Transfer.move]
  by_cases yes : allowed ma n
  · rw [ite_eq_left (test.mpr yes),UInt64.zero_add]
    refine .inl ⟨yes,_,rfl,?_⟩
    have source := OwnerDual.leftStep im
      (StoreImage.word im.left 83 (word ma 83-n) (by omega)) (length64 _ _ _ (by omega))
    have both := OwnerDual.rightStep source (StoreImage.word source.right 45 n (by omega))
      (length64 _ _ _ (by omega))
    have fits : n ≤ word ma 83 := by rw [UInt64.le_iff_toNat_le,wordNat]; exact yes.2.1
    rw [write64,write64,UInt64.toNat_sub_of_le _ _ fits,wordNat] at both
    exact both
  · rw [ite_eq_right (mt test.mp yes)]
    exact .inr ⟨yes,rfl⟩


omit im ms ps empty in
theorem level {a b : Ptr} (x : Owner.move a b n s = .ok () t) (y : Owner.bump m p t = .ok () u) :
    u.stackSp = s.stackSp := by
  rw [OwnerProof.moveStep] at x
  rw [OwnerProof.bumpStep] at y
  split at x <;> cases x
  split at y <;> cases y
  rfl

def shift (m p n : Ptr) : SolanaM Unit := do
  Owner.move (m+83) (p+45) n
  Owner.bump m 101

theorem paid :
    (∃ t, shift m p n s = .ok () t) ↔ allowed ma n ∧ LaneEndCounter.fits ma 101 := by
  have size : (debit ma n).data.length = ma.data.length := LaneEndField.len (by omega)
  have same : LaneEndCounter.fits (debit ma n) 101 ↔ LaneEndCounter.fits ma 101 := by
    unfold LaneEndCounter.fits debit
    rw [LaneEndField.same (by omega) (.inr (by decide))]
  simp only [shift,bind_ok_iff,OwnerContext.one]
  rcases receipt (n := n) im ms ps empty with ⟨ok,t,moved,both⟩ | ⟨no,err⟩
  · have post : LaneEndFrame.At t m ma.data.length (debit ma n) := ⟨both.left,size⟩
    rcases LaneEndCounter.bump post (i := 101) (by omega) with ⟨fit,u,op,_⟩ | ⟨no,err⟩
    · exact ⟨fun _ => ⟨ok,same.mp fit⟩,fun _ => ⟨u,t,moved,op⟩⟩
    · change Owner.bump m 101 t = .err 6010 t at err
      simp [moved,err,mt same.mpr no]
  · simp [err,no]

theorem output (ok : shift m p n s = .ok () t) :
    OwnerDual.Both s t m p (put (debit ma n).data 101 (encode 8 (read ma.data 101 8+1)))
      (credit pos n).data ∧ t.stackSp = s.stackSp := by
  obtain ⟨⟨⟩,v,x,y⟩ := (bind_ok_iff ..).mp ok
  refine ⟨?_,level x y⟩
  rcases receipt (n := n) im ms ps empty with ⟨_,u,moved,both⟩ | ⟨_,err⟩
  · rw [moved] at x
    cases x
    have size : (debit ma n).data.length = ma.data.length := LaneEndField.len (by omega)
    have post : LaneEndFrame.At v m ma.data.length (debit ma n) := ⟨both.left,size⟩
    rcases LaneEndCounter.bump post (i := 101) (by omega) with ⟨_,w,op,z⟩ | ⟨_,err⟩
    · change Owner.bump m 101 v = .ok () w at op
      rw [op] at y
      cases y
      have out := OwnerDual.leftStep both z ((LaneEndCounter.size post (by omega)).trans size.symm)
      have same : read (debit ma n).data 101 8 = read ma.data 101 8 :=
        LaneEndField.same (by omega) (.inr (by decide))
      unfold LaneEndCounter.next LaneEndWire.set at out
      simp only [same] at out
      exact out
    · change Owner.bump m 101 v = .err 6010 v at err
      rw [err] at y
      contradiction
  · rw [err] at x
    contradiction

end Program.BackstopRegisterDebit
