import BankFault

namespace Program.BankShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! A successful two-account call has original (nonduplicate) slots.
The required signature, writable flag and fixed layout follow from
the raw markers and header checks before any address assumption. -/
theorem original {q : Ptr} (slot : ValidAccSlot s q a)
    (marker : s.mem q = ABI.nonDupMarker) : a.isDup = false := by
  cases flag : a.isDup
  · rfl
  rw [ValidAccSlot,ite_eq_left flag] at slot
  exact False.elim (slot.2 (slot.1.symm.trans marker))

theorem headers (wire : ValidSerializedInput s p [a,d] len)
    (op : Owner.entry p s = .ok () t) :
    a.isDup = false ∧ d.isDup = false ∧ a.isSigner ≠ 0 ∧ d.isWritable ≠ 0 ∧
    d.dataLen.toNat = 1698 := by
  obtain ⟨marker,sign⟩ := OwnerPairSpec.signed wire rfl op
  have one : ValidAccSlot s (accPtr p [a,d] 0) a := wire.slotsValid 0 (by simp)
  have two : ValidAccSlot s (accPtr p [a,d] 1) d := wire.slotsValid 1 (by simp)
  have owner := original one marker
  rw [ValidAccSlot,ite_eq_right (by simp [owner])] at one
  rw [one.2.1] at sign
  rw [OwnerPair.route wire rfl marker (by rw [one.2.1]; exact sign)] at op
  split at op
  · contradiction
  next _ u ok =>
    obtain ⟨auth,_,_⟩ := (OwnerEntry.marginCheck ..).mp ok
    obtain ⟨unique,writable,_,size,_⟩ := auth
    have margin := original two unique
    rw [ValidAccSlot,ite_eq_right (by simp [margin])] at two
    have write := two.2.2.1
    have width := two.2.2.2.2.2.2.2.1
    have eq := width.symm.trans size
    exact ⟨owner,margin,sign,fun z => writable (write.trans z),by rw [eq];rfl⟩

theorem rollback {step : SvmStep Unit} (no : ¬ GovernProof.Success step) :
    ∃ code scratch, step = .err code scratch ∧ OwnerReceipt.visible s step = s := by
  cases step with
  | err code scratch => exact ⟨code,scratch,rfl,rfl⟩
  | ok u t => exact False.elim (no ⟨t,by cases u;rfl⟩)

theorem refused (wire : ValidSerializedInput s p [a,d] len)
    (bad : a.isDup = true ∨ d.isDup = true ∨ a.isSigner = 0 ∨ d.isWritable = 0 ∨
      d.dataLen.toNat ≠ 1698) :
    ∃ code scratch, Owner.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Owner.entry p s) = s := by
  apply rollback
  rintro ⟨t,op⟩
  obtain ⟨one,two,sig,w,sz⟩ := headers wire op
  simp [one,two,sig,w,sz] at bad

end Program.BankShape
