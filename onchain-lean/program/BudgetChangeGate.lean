import BudgetChangeRule

namespace Program.BudgetChangeGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (bind)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

private theorem next (x : Ptr) :
    (x != 0xffffffffffffffff) = true ↔ x.toNat + 1 < 2^64 := by
  rw [bne_iff_ne, Ne, ← UInt64.toNat_inj]
  have := x.toNat_lt
  change x.toNat ≠ 18446744073709551615 ↔ _
  omega

abbrev save (p : Ptr) (data msg : Bytes) :=
  BudgetChange.save p (UInt64.ofNat (limit msg)) (UInt64.ofNat (revision data))
    (UInt64.ofNat (sequence data)) (UInt16.ofNat (stress msg))

/-- Decode the six input quantities, decide eligibility before overflow and
leave all bytes untouched on either refusal. -/
theorem step (row : BytesAt s p data) (signed : BytesAt s ix msg)
    (wide : 26 ≤ msg.length) (size : 76 ≤ data.length) :
    BudgetChange.change p ix s =
      if capacity data msg then
        if advances data then save p data msg s else .err 6010 s
      else .err 6011 s := by
  have r : (s.readU64 (p+52)).toNat = revision data := read64 row 52 (by omega)
  have h : (s.readU64 (p+60)).toNat = assigned data := read64 row 60 (by omega)
  have q : (s.readU64 (p+68)).toNat = sequence data := read64 row 68 (by omega)
  have e : (s.readU64 (ix+8)).toNat = expected msg := read64 signed 8 (by omega)
  have c : (s.readU64 (ix+16)).toNat = limit msg := read64 signed 16 (by omega)
  have z : (s.readU16 (ix+24)).toNat = stress msg := OwnerRead.read16 signed 24 (by omega)
  have ok : (s.readU64 (p+52) == s.readU64 (ix+8) && s.readU64 (ix+16) >= s.readU64 (p+60) &&
      s.readU16 (ix+24) <= 10000) = true ↔ capacity data msg := by
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
      UInt16.le_iff_toNat_le,← UInt64.toNat_inj,r,e,c,h,z,and_assoc]
    rfl
  simp only [BudgetChange.change,loadU64,rawLoadU64,loadU16,rawLoadU16,Bind.bind,
    SolanaM.bind,SolanaM.require,ok,next,r,q]
  by_cases first : capacity data msg
  · rw [ite_eq_left first,ite_eq_left first]
    by_cases rev : revision data + 1 < 2^64
    · rw [ite_eq_left rev]
      by_cases seq : sequence data + 1 < 2^64
      · rw [ite_eq_left (show advances data from ⟨rev,seq⟩),ite_eq_left seq]
        simp only [SolanaM.pure,save,← c,← r,← q,← z,UInt64.ofNat_toNat,UInt16.ofNat_toNat]
      · rw [ite_eq_right (show ¬ advances data from fun a => seq a.2),ite_eq_right seq];rfl
    · rw [ite_eq_right rev,ite_eq_right (not_and_of_not_left _ rev)];rfl
  · rw [ite_eq_right first,ite_eq_right first];rfl

end Program.BudgetChangeGate
