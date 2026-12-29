import BankWireSupport

namespace Program.BankWireExtra
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime}
    (valid : ValidSerializedInput s p xs len) (many : 2 < xs.length)
    (size : 8 ≤ len)
    (selected : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag ∧ 49 ≤ len)

abbrev check (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  OwnerWire.extra (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)

include valid many in
theorem select : OwnerWire.entry p s = OwnerWire.many p (UInt64.ofNat xs.length) s := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,valid.numAccsEq]
  have large : UInt64.ofNat xs.length > 2 := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt valid.lenLt64]
    exact many
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,large,ite_true]
  cases OwnerWire.many p (UInt64.ofNat xs.length) s <;> rfl

include valid many size selected in
theorem route : OwnerWire.entry p s = check p xs len s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]; exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using valid.skipAccounts_valid 0 (Nat.zero_le _)
  have next := valid.nextCursor_at (k := 0) (by omega)
  have top : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    valid.accPtr_toNat (Nat.le_refl _)
  have limit := valid.noWrap
  have base : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have im : BytesAt s (OwnerPair.message p xs) (message s p xs len) := image (by omega)
  have le : 8 ≤ (message s p xs len).length := by
    rw [message,length]
    exact (UInt64.le_iff_toNat_le ..).mp size
  have ready : (s.readU64 (OwnerPair.message p xs) == 0x65c98451b3bd65eb ||
      (s.readU64 (OwnerPair.message p xs) == 0xb580eb6c4c2e1ef2 && decide (len >= 49))) = true := by
    rcases selected with left | ⟨right,big⟩
    · have w : s.readU64 (OwnerPair.message p xs) = 0x65c98451b3bd65eb :=
        (AccountImage.tagEq im le _).mpr left
      simp [w]
    · have w : s.readU64 (OwnerPair.message p xs) = 0xb580eb6c4c2e1ef2 :=
        (AccountImage.tagEq im le _).mpr right
      simp [w,big]
  rw [select valid many]
  unfold OwnerPair.message at ready
  simp only [OwnerWire.many,Bind.bind,SolanaM.bind,first,after,rawLoadU64,valid.ixLenEq,size,
    ite_true,loadU64,UInt64.add_zero,ready,next]
  cases eq : check p xs len s <;> unfold check OwnerPair.program OwnerPair.message at eq <;>
    rw [eq] <;> rfl

end Program.BankWireExtra
