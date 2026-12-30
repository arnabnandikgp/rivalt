import RestingCalc
import PackedRights

namespace Program.RestingSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingCalc (move count)
variable {s t : SvmState} {before old held code amount : UInt64} {num : UInt32}
    {opened closed : Bool} {b : Nat}

theorem change : move before old held code s = .ok amount t ↔
    old.toNat ≤ before.toNat ∧ amount.toNat + old.toNat = before.toNat + held.toNat ∧ t = s := by
  simp only [move,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨le,rfl⟩,_,⟨fit,rfl⟩,rfl,rfl⟩
    have sub := UInt64.le_iff_toNat_le.mp le
    rw [u64_add_toNat_noWrap (PackedWalk.fits.mp fit),u64_sub_toNat_noWrap sub]
    exact ⟨sub,by omega,rfl⟩
  · rintro ⟨le,eq,rfl⟩
    have sum : amount.toNat = (before-old).toNat + held.toNat := by
      rw [u64_sub_toNat_noWrap le]
      omega
    have yes := (PackedAmount.sum _ _ _).mpr sum
    exact ⟨_,⟨UInt64.le_iff_toNat_le.mpr le,rfl⟩,_,⟨yes.1,rfl⟩,yes.2,rfl⟩

theorem possible :
    (∃ v, move before old held code s = .ok v s) ↔
      old.toNat ≤ before.toNat ∧ before.toNat - old.toNat + held.toNat < 2^64 := by
  simp only [change,and_true]
  constructor
  · rintro ⟨v,le,eq⟩
    have := v.toNat_lt
    omega
  · rintro ⟨le,fit⟩
    refine ⟨UInt64.ofNat (before.toNat - old.toNat + held.toNat),le,?_⟩
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
    omega

def bit (b : Bool) : Nat := if b then 1 else 0

theorem adjusted : count num opened closed s = .ok amount t ↔
    bit closed ≤ num.toNat ∧ amount.toNat + bit closed = num.toNat + bit opened ∧
      amount.toNat < 2^32 ∧ t = s := by
  have inRange := num.toNat_lt
  let drop : UInt64 := if closed then 1 else 0
  let add : UInt64 := if opened then 1 else 0
  have minus : drop.toNat = bit closed := by cases closed <;> rfl
  have plus : add.toNat = bit opened := by cases opened <;> rfl
  have small : bit opened ≤ 1 := by cases opened <;> decide
  have first : drop ≤ num.toUInt64 ↔ bit closed ≤ num.toNat := by
    rw [UInt64.le_iff_toNat_le,minus,UInt32.toNat_toUInt64]
  have exactCount (good : drop ≤ num.toUInt64) :
      (num.toUInt64 - drop + add).toNat = num.toNat - bit closed + bit opened := by
    have sub := u64_sub_toNat_noWrap (UInt64.le_iff_toNat_le.mp good)
    rw [UInt32.toNat_toUInt64,minus] at sub
    rw [u64_add_toNat_noWrap (by rw [sub,plus];omega),sub,plus]
  simp only [count,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨le,rfl⟩,_,⟨fit,rfl⟩,rfl,rfl⟩
    have sub := first.mp le
    rw [UInt64.le_iff_toNat_le,exactCount le,show (0xffffffff:UInt64).toNat = 4294967295 by rfl] at fit
    rw [exactCount le]
    exact ⟨sub,by omega,by omega,rfl⟩
  · rintro ⟨le,eq,fit,rfl⟩
    have hit := first.mpr le
    exact ⟨_,⟨hit,rfl⟩,_,⟨by rw [UInt64.le_iff_toNat_le,exactCount hit,
      show (0xffffffff:UInt64).toNat = 4294967295 by rfl];omega,rfl⟩,
      UInt64.toNat_inj.mp (by rw [exactCount hit];omega),rfl⟩

end Program.RestingSlot
