import BankTable
import BankPreserve

namespace Program.BankRegion
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable BankFrame
variable {writes : Nat → Prop}

/-! Only the specified in-bounds data windows may change. Scratch
below the caller's stack pointer is outside the projected bank. -/
def Only (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (writes : Nat → Prop) :=
  ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat →
    (∀ j, j < xs.length → writes j →
      ¬inSpanNat (data p xs j) (descriptor xs j).dataLen.toNat k) →
    t.mem k = s.mem k

variable (tab : Table s p xs len)
include tab

theorem order (le : i ≤ j) (hi : j ≤ xs.length) :
    (accPtr p xs i).toNat ≤ (accPtr p xs j).toNat := by
  induction le with
  | refl => exact Nat.le_refl _
  | @step j _ ih =>
    have b := bound tab (i := j) hi
    have := b.limit
    rw [b.data] at this
    exact Nat.le_trans (ih (by omega)) (Nat.le_trans (by omega) this)

theorem ends (hi : i < xs.length) (le : i < j) (hj : j ≤ xs.length) :
    (data p xs i).toNat+(descriptor xs i).dataLen.toNat ≤ (accPtr p xs j).toNat :=
  Nat.le_trans (bound tab hi).limit (order tab le hj)

theorem offset (hi : i < xs.length) :
    (data p xs i).toNat = (accPtr p xs i).toNat + 88 := (bound tab hi).data

theorem starts (hi : i < xs.length) : p.toNat+8 ≤ (accPtr p xs i).toNat := by
  have le := order tab (Nat.zero_le i) (Nat.le_of_lt hi)
  rw [tab.wire.accPtr_toNat (Nat.zero_le _)] at le
  omega

theorem noHeader (hi : i < xs.length) (only : Only s t p xs writes) :
    same s t (accPtr p xs i) 88 := by
  intro k low high
  have := (bound tab hi).base
  apply only k (Nat.le_trans tab.below (by omega))
  intro j hj _
  unfold inSpanNat
  rcases Nat.lt_or_ge j i with earlier | later
  · have := ends tab hj earlier (Nat.le_of_lt hi)
    omega
  · have := order tab later (Nat.le_of_lt hj)
    have := offset tab hj
    omega

theorem noData (hi : i < xs.length) (only : Only s t p xs writes) (untouched : ¬writes i) :
    same s t (data p xs i) (descriptor xs i).dataLen.toNat := by
  intro k low high
  have := (bound tab hi).base
  have := offset tab hi
  apply only k (Nat.le_trans tab.below (by omega))
  intro j hj changed
  unfold inSpanNat
  rcases Nat.lt_trichotomy j i with earlier | rfl | later
  · have := ends tab hj earlier (Nat.le_of_lt hi)
    omega
  · contradiction
  · have := ends tab hi later (Nat.le_of_lt hj)
    have := offset tab hj
    omega

end Program.BankRegion
