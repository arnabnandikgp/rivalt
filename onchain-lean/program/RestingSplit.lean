import RestingTerms
import RestingBasis

namespace Program.RestingSplit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingTerms (trigger splitLots)
variable {s t : SvmState} {quantity a b c price : Ptr} {kind : UInt8} {exact : Bool}

def Trigger (kind : UInt8) (price : UInt64) :=
  (kind = 0 ∧ price = 0) ∨
    (kind = 1 ∨ kind = 2) ∧ 0 < price.toNat ∧ price.toNat ≤ 1000000000000000

theorem triggerIff : trigger kind price s = .ok () t ↔ Trigger kind price ∧ t = s := by
  simp only [trigger,Trigger,require_ok_iff,Bool.and_eq_true,Bool.or_eq_true,
    beq_iff_eq,decide_eq_true_eq,gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,and_assoc]
  rfl

def Split (exact : Bool) (qty a b c : Nat) :=
  if exact then a+b+c = qty ∧ (a = 0 ∨ b = 0 ∨ c = 0)
  else a = 0 ∧ b = 0 ∧ c = 0

theorem checked : splitLots exact quantity a b c s = .ok () t ↔
    Split exact quantity.toNat a.toNat b.toNat c.toNat ∧ t = s := by
  have hi := quantity.toNat_lt
  have sum (h : Split exact quantity.toNat a.toNat b.toNat c.toNat) :
      a.toNat+b.toNat+c.toNat < 2^64 := by unfold Split at h;split at h <;> omega
  have eq (fit : a.toNat+b.toNat+c.toNat < 2^64) :
      (a+b+c).toNat = a.toNat+b.toNat+c.toNat := by
    have first := u64_add_toNat_noWrap (a := a) (b := b) (by omega)
    rw [u64_add_toNat_noWrap (by rw [first];exact fit),first]
  simp only [splitLots,bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,
    PackedWalk.fits]
  constructor
  · rintro ⟨_,⟨fit,rfl⟩,_,⟨full,rfl⟩,last⟩
    rw [u64_add_toNat_noWrap fit] at full
    cases exact <;>
      simp only [Bool.false_eq_true,ite_false,ite_true,require_ok_iff,Bool.and_eq_true,
        Bool.or_eq_true,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,eq full,or_assoc] at last
    · exact ⟨by change _ ∧ _ ∧ _;omega,last.2⟩
    · exact ⟨last.1,last.2⟩
  · rintro ⟨ok,rfl⟩
    have all := sum ok
    have fit : a.toNat+b.toNat < 2^64 := by omega
    refine ⟨_,⟨fit,rfl⟩,_,⟨by rw [u64_add_toNat_noWrap fit];exact all,rfl⟩,?_⟩
    cases exact <;>
      simp only [Bool.false_eq_true,ite_false,ite_true,require_ok_iff,Bool.and_eq_true,
        Bool.or_eq_true,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,eq all,Split,or_assoc] at *
    · exact ⟨by omega,trivial⟩
    · exact ⟨ok,trivial⟩

end Program.RestingSplit
