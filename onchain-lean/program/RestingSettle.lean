import RestingRelease

namespace Program.RestingSettle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRights (Claim)
open RestingCalc (applyFill)
open RestingShare (due)
open RestingFill (Eligible lock remainingFee)
variable {s t : SvmState} {amount risk placed : UInt64} {a d : Nat} {post : List Claim}
    {fee quantity charge remaining expected : UInt64} {partialOK : Bool}
    {generation current rev initial total : UInt64}

/-- The post amount equals the untouched sibling holds plus the
new remaining hold. This specification uses unbounded naturals. -/
abbrev Plan (generation current rev expected placed initial remaining risk fee quantity charge
    total : UInt64) (partialOK : Bool) (amount : UInt64) :=
  generation = current ∧ RestingRelease.Allowed rev expected risk fee total ∧
    Eligible placed remaining fee quantity charge partialOK ∧
    amount.toNat = total.toNat - (risk.toNat + fee.toNat) +
      lock placed.toNat initial.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat

theorem complete (bound : placed.toNat ≤ 100000000) :
    applyFill generation current rev expected placed initial remaining risk fee quantity charge
      total partialOK s = .ok amount t ↔
    Plan generation current rev expected placed initial remaining risk fee quantity charge
      total partialOK amount ∧ t = s := by
  simp only [applyFill,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,RestingRelease.released,
    RestingFill.checked bound,RestingSlot.change,UInt64.toNat_zero,Nat.add_zero,Nat.zero_le,true_and]
  constructor
  · rintro ⟨_,⟨gen,rfl⟩,v,_,⟨ok,balance,rfl⟩,w,_,⟨valid,hold,rfl⟩,eq,rfl⟩
    exact ⟨⟨gen,ok,valid,by rw [eq,← hold,← balance,Nat.add_sub_cancel]⟩,rfl⟩
  · rintro ⟨⟨gen,ok,valid,eq⟩,rfl⟩
    obtain ⟨v,op⟩ := (RestingRelease.possible (s := t)).mpr ok
    have balance := (RestingRelease.released.mp op).2.1
    rw [← balance,Nat.add_sub_cancel] at eq
    let kept := lock placed.toNat initial.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat
    have small : kept < 2^64 := Nat.lt_of_le_of_lt (Nat.le_add_left _ _)
      (eq ▸ amount.toNat_lt)
    have exactHold : (UInt64.ofNat kept).toNat = kept := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small]
    exact ⟨_,⟨gen,rfl⟩,v,_,⟨ok,balance,rfl⟩,_,_,⟨valid,exactHold,rfl⟩,
      by rw [exactHold];exact eq,rfl⟩

theorem noGrowth (valid : Eligible placed remaining fee quantity charge partialOK)
    (basis : risk.toNat = due initial.toNat remaining.toNat placed.toNat) :
    lock placed.toNat initial.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat +
      charge.toNat ≤ risk.toNat + fee.toNat := by
  obtain ⟨pos,le,_,cap,_,budget⟩ := valid
  have h := RestingShare.reduced (a := initial.toNat) (d := placed.toNat) (by omega)
    (Nat.sub_le remaining.toNat quantity.toNat)
  rw [lock,remainingFee]
  split <;> omega

theorem final (valid : Eligible placed remaining fee quantity charge partialOK)
    (full : quantity = remaining) :
    lock placed.toNat initial.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat = 0 := by
  obtain ⟨pos,le,_,cap,_,_⟩ := valid
  have zero : due initial.toNat 0 placed.toNat ≤ 0 :=
    (RestingShare.bound (by omega)).mpr (by simp)
  simp [lock,remainingFee,full,Nat.eq_zero_of_le_zero zero]

end Program.RestingSettle
