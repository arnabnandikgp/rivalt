import LaneStartCapacity
import LaneEndPrincipal
import LaneEndCounter

namespace Program.LaneStartDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndSigns LaneEndWire LaneEndCredit
variable {s t u : SvmState} {m p n : Ptr} {ma pos : Raw}

def allowed (ma : Raw) (n : Ptr) :=
  0 < n.toNat ∧ n.toNat ≤ read ma.data 83 8 ∧ read ma.data 83 8 ≤ limit

def debit (ma : Raw) (n : Ptr) := set ma 83 8 (read ma.data 83 8 - n.toNat)
def credit (pos : Raw) (n : Ptr) := set pos 45 8 n.toNat

variable (im : OwnerDual.Both s s m p ma.data pos.data)
    (ms : ma.data.length = 1698) (ps : pos.data.length = 157) (empty : read pos.data 45 8 = 0)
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
    unfold allowed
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

omit im ps empty in
theorem size (n : Ptr) : (debit ma n).data.length = 1698 :=
  (LaneEndField.len (by omega)).trans ms

omit im ms empty in
theorem credited (n : Ptr) : (credit pos n).data.length = 157 :=
  (LaneEndField.len (by omega)).trans ps

omit im ps empty in
theorem same (n : Ptr) {i w : Nat} (after : 91 ≤ i) :
    read (debit ma n).data i w = read ma.data i w :=
  LaneEndField.same (by omega) (.inr after)

end Program.LaneStartDebit
