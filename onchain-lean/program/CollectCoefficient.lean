import Collect
import Venue.Portfolio
import FundSigned

namespace Program.CollectCoefficient
open LeanSVM Venue Portfolio WideMemory ActivateProof

theorem bound (lo hi : UInt64) :
    Activate.inRange lo hi 0x85acef8100000000 0x4ee2d6d415b = true ↔
    -(10^32) ≤ pair lo hi ∧ pair lo hi ≤ 10^32 := by
  have h := hi.toNat_lt
  have l := lo.toNat_lt
  simp only [Activate.inRange,pair,ifTrue,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,← UInt64.toNat_inj,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    show (0x4ee2d6d415b:UInt64).toNat = 0x4ee2d6d415b by rfl,
    show (0x85acef8100000000:UInt64).toNat = 0x85acef8100000000 by rfl,
    show (0-0x4ee2d6d415b-1:UInt64).toNat = 0xfffffb11d292bea4 by rfl,
    show (0-0x85acef8100000000:UInt64).toNat = 0x7a53107f00000000 by rfl]
  omega

theorem check (s : SvmState) (p : Ptr) :
    Collect.coefficient p s = SolanaM.require
      (within (FundSigned.signed (value s p)) coefficientLimit) 6012 s := by
  simp only [Collect.coefficient,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,
    value,FundSigned.pair]
  have eq (lo hi : UInt64) :
      Activate.inRange lo hi 0x85acef8100000000 0x4ee2d6d415b =
        within (pair lo hi) coefficientLimit := by
    apply Bool.eq_iff_iff.mpr
    rw [bound,within,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq]
  rw [eq]

def ValidZero (s : SvmState) (slot : Ptr) : Prop :=
  within (FundSigned.signed (value s (slot+44))) coefficientLimit = true ∧
  within (FundSigned.signed (value s (slot+60))) coefficientLimit = true ∧
  value s (slot+12) = 0 ∧ value s (slot+28) = 0

theorem flat (s : SvmState) (slot : Ptr) (short : Bool) :
    (∃ z, Collect.position slot 0 short s = .ok () z) ↔ ValidZero s slot := by
  have all (f : Bool) (t v : SvmState) (a : Unit) :
      SolanaM.require f 6012 t = .ok a v ↔ f = true ∧ v = t := by
    cases f <;> cases a <;> simp [SolanaM.require,SolanaM.pure,SolanaM.fail,eq_comm]
  simp only [Collect.position,LeanSVM.Verify.bind_ok_iff,beq_self_eq_true,ite_true,check,all]
  simp [WideOperation.zero,ValidZero]
  constructor
  · rintro ⟨z,t,⟨a,rfl⟩,u,⟨b,rfl⟩,⟨c,rfl⟩,d⟩
    exact ⟨a,b,c,d⟩
  · rintro ⟨a,b,c,d⟩
    exact ⟨_,_,⟨a,rfl⟩,_,⟨b,rfl⟩,⟨c,rfl⟩,d⟩

end Program.CollectCoefficient
