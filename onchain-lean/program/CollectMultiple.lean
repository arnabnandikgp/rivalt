import Collect
import WideMemory

namespace Program.CollectMultiple
open LeanSVM WideMemory

/-! Position basis and funding checkpoint divisibility. The two
base-2^32 partial dividends fit for every admitted position size. -/
def step (x y d : UInt64) := (x * 4294967296 + y) % d

theorem exactStep (x y d : UInt64) (pos : 0 < d.toNat) (limit : d.toNat ≤ 10^8)
    (lo : y.toNat < 2^32) :
    (step (x%d) y d).toNat = (x.toNat * 2^32 + y.toNat) % d.toNat := by
  have h := Nat.mod_lt x.toNat pos
  rw [step,UInt64.toNat_mod,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_mod,
    show (4294967296 : UInt64).toNat = 2^32 by rfl,Nat.mod_eq_of_lt
      (by omega : x.toNat % d.toNat * 2^32 < 2^64),
    Nat.mod_eq_of_lt (by omega : x.toNat % d.toNat * 2^32 + y.toNat < 2^64)]
  rw [← Nat.mod_add_mod, Nat.mod_mul_mod, Nat.mod_add_mod]

theorem remainder (hi lo d : UInt64) (pos : 0 < d.toNat) (limit : d.toNat ≤ 10^8) :
    (step (step (hi%d) (lo >>> 32) d % d) (lo &&& 0xffffffff) d).toNat =
      WideValue.join lo hi % d.toNat := by
  have := lo.toNat_lt
  rw [exactStep _ _ _ pos limit (by rw [WideProof.low];omega),
    exactStep _ _ _ pos limit (by rw [WideProof.high];omega),WideProof.high,WideProof.low,
    ← Nat.mod_add_mod,Nat.mod_mul_mod,Nat.mod_add_mod]
  congr 1
  unfold WideValue.join
  omega

theorem read (s : SvmState) (p d : Ptr) (pos : 0 < d.toNat) (limit : d.toNat ≤ 10^8) :
    Collect.multiple p d s = .ok (decide (value s p % d.toNat = 0)) s := by
  have eq := remainder (s.readU64 (p+8)) (s.readU64 p) d pos limit
  simp only [Collect.multiple,loadU64,rawLoadU64,Bind.bind,SolanaM.bind,UInt64.add_zero,
    Pure.pure,SolanaM.pure,SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  rw [beq_iff_eq,← UInt64.toNat_inj,decide_eq_true_eq]
  have again (x b : UInt64) : step x b d % d = step x b d := by
    rw [step,← UInt64.toNat_inj,UInt64.toNat_mod,UInt64.toNat_mod,Nat.mod_mod]
  rw [again] at eq
  unfold step at eq
  rw [eq];rfl

end Program.CollectMultiple
