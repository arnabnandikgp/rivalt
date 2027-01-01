import RestingFill

namespace Program.RestingRelease
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingCalc (release)
variable {s t u : SvmState} {amount risk : UInt64} {y : Nat} {fee expected : UInt64}
    {rev total : UInt64}

abbrev Allowed (rev expected risk fee total : UInt64) :=
  rev = expected ∧ rev.toNat + 1 < 2^64 ∧ risk.toNat + fee.toNat ≤ total.toNat

theorem released :
    release rev expected risk fee total s = .ok amount t ↔
      Allowed rev expected risk fee total ∧
      amount.toNat + (risk.toNat + fee.toNat) = total.toNat ∧ t = s := by
  simp only [release,bind_ok_iff,RestingFill.revisionStep,OwnerContext.one,require_ok_iff,
    decide_eq_true_eq,RestingSlot.change,UInt64.toNat_zero,Nat.add_zero]
  constructor
  · rintro ⟨v,_,⟨eq,inc,rfl⟩,_,⟨fit,rfl⟩,le,exactSum,rfl⟩
    rw [u64_add_toNat_noWrap (PackedWalk.fits.mp fit)] at le exactSum
    exact ⟨⟨eq,inc ▸ v.toNat_lt,le⟩,exactSum,rfl⟩
  · rintro ⟨⟨eq,inc,le⟩,exactSum,rfl⟩
    have fits := Nat.lt_of_le_of_lt le total.toNat_lt
    rw [u64_add_toNat_noWrap fits]
    exact ⟨rev+1,_,⟨eq,u64_add_toNat_noWrap (by exact inc),rfl⟩,_,
      ⟨PackedWalk.fits.mpr fits,rfl⟩,le,exactSum,rfl⟩

theorem possible : (∃ v, release rev expected risk fee total s = .ok v s) ↔
    Allowed rev expected risk fee total := by
  constructor
  · rintro ⟨v,h⟩
    exact (released.mp h).1
  · intro ok
    have le := ok.2.2
    have bound := total.toNat_lt
    refine ⟨UInt64.ofNat (total.toNat - (risk.toNat+fee.toNat)),released.mpr ⟨ok,?_,rfl⟩⟩
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    omega

theorem stale (op : release rev expected risk fee total s = .ok amount t) :
    ¬∃ y u, release (rev+1) expected risk fee amount t = .ok y u := by
  obtain ⟨eq,inc,_⟩ := (released.mp op).1
  rintro ⟨_,_,hit⟩
  have next := congrArg UInt64.toNat (released.mp hit).1.1
  rw [u64_add_toNat_noWrap (by exact inc),← eq,UInt64.toNat_one] at next
  omega

end Program.RestingRelease
