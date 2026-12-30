import BankWire

namespace Program.BankLayout
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankWire
variable (h : ValidSerializedInput s p xs len)
include h

theorem instruction (lo : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) :
    s.stackSp.toNat ≤ (OwnerPair.message p xs).toNat ∧
    BytesAt s (OwnerPair.message p xs) (message s p xs len) ∧
    Address.Stored s (OwnerPair.program p xs len) (program s p xs len) := by
  have high := h.noWrap
  have base := h.aboveAccLo
  have baseEq : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.accPtr_toNat (Nat.le_refl _)
  have first : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have last : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  exact ⟨by omega,image (by omega),stored (by omega) (by omega)⟩

theorem slot (atIndex : xs[i]? = some a) (original : a.isDup = false) :
    let q := accPtr p xs i
    ValidAccSlot s q a ∧ ACC_MEM_LO.toNat ≤ q.toNat ∧
    q.toNat+88+a.dataLen.toNat ≤ (accPtr p xs (i+1)).toNat ∧
    (accPtr p xs (i+1)).toNat ≤ (OwnerPair.message p xs).toNat ∧
    q.toNat+88+a.dataLen.toNat < 2^64 := by
  obtain ⟨lt,eq⟩ := List.getElem?_eq_some_iff.mp atIndex
  have valid := h.slotsValid i lt
  rw [eq] at valid
  have bound := valid
  rw [ValidAccSlot,ite_eq_right (by simp [original])] at bound
  have stride : 88+a.dataLen.toNat ≤ a.stride.toNat := by
    have := (accStride_bounds _ bound.2.2.2.2.2.2.2.2).1
    rw [SerializedAccSpec.stride,ite_eq_right (by simp [original])]
    omega
  have next := accOffsetNat_succ lt
  rw [eq] at next
  have size := accOffsetNat_le_total (k := i+1) lt
  have first := h.accPtr_toNat (Nat.le_of_lt lt)
  have endAt := h.accPtr_toNat (k := i+1) lt
  have hi := h.noWrap
  have low := h.aboveAccLo
  have last : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  exact ⟨valid,by omega,by omega,by omega,by omega⟩

end Program.BankLayout
