import CollectQuotient

namespace Program.CollectCeiling
open LeanSVM CollectQuotient

/-! A refusal at the high word or on the last carry is exactly
a rounded result too large for an unsigned 64-bit charge. -/
def charge (n d : Nat) := n / d + if n % d = 0 then 0 else 1

def answer (s : SvmState) (k : Nat) : SvmStep UInt64 :=
  if k < 2^64 then .ok (UInt64.ofNat k) s else .err 6012 s

def finish (s : SvmState) (q r : UInt64) : SvmStep UInt64 :=
  if r = 0 then .ok q s
  else if q = 0xffffffffffffffff then .err 6012 s else .ok (q+1) s

theorem rounded (s : SvmState) (q r : UInt64) :
    finish s q r = answer s (q.toNat + if r.toNat = 0 then 0 else 1) := by
  have lt := q.toNat_lt
  by_cases z : r = 0
  · simp [finish,answer,z,show q.toNat < 2^64 from lt]
  have ne : r.toNat ≠ 0 := fun eq => z (UInt64.toNat_inj.mp eq)
  by_cases m : q = 0xffffffffffffffff
  · subst q
    rw [finish,ite_eq_right z,ite_eq_left rfl,ite_eq_right ne,answer,ite_eq_right (by decide)]
  · have neMax : q.toNat ≠ 2^64 - 1 := fun eq => m (UInt64.toNat_inj.mp eq)
    have fit : q.toNat + 1 < 2^64 := by omega
    rw [finish,ite_eq_right z,ite_eq_right m,ite_eq_right ne,answer,ite_eq_left fit]
    simp

theorem program (s : SvmState) (p d : Ptr) :
    Collect.ceiling p d s =
      if (s.readU64 (p+8)) < d then
        let qr := divide (s.readU64 (p+8)) (s.readU64 p) d
        finish s qr.1 qr.2
      else .err 6012 s := by
  by_cases h : s.readU64 (p+8) < d
  · rw [ite_eq_left h]
    generalize eq : divide (s.readU64 (p+8)) (s.readU64 p) d = qr
    obtain ⟨q,r⟩ := qr
    simp only [divide,Prod.mk.injEq] at eq
    simp only [Collect.ceiling,loadU64,rawLoadU64,Bind.bind,SolanaM.bind,
      SolanaM.require,UInt64.add_zero,h,decide_true,ite_true,Pure.pure,SolanaM.pure,
      show ∀ a b : UInt64, a*65536+b = CollectDigits.extend a b from fun _ _ => rfl,
      eq.1,eq.2]
    by_cases z : r = 0 <;> by_cases m : q = 0xffffffffffffffff <;>
      simp [finish,z,m] <;> rfl
  · simp [Collect.ceiling,loadU64,rawLoadU64,Bind.bind,SolanaM.bind,
      SolanaM.require,h,SolanaM.fail]

theorem read (s : SvmState) (p d : Ptr) (pos : 0 < d.toNat) (limit : d.toNat ≤ 10^12) :
    Collect.ceiling p d s = answer s (charge (WideMemory.value s p) d.toNat) := by
  rw [program]
  split
  · rename_i h
    have pair := Prod.mk.inj (exactWords _ (s.readU64 p) d (UInt64.lt_iff_toNat_lt.mp h) limit)
    simp only [rounded,pair.1,pair.2,WideMemory.value,charge]
    rfl
  · rename_i h
    have upper : 2^64 * d.toNat ≤ WideMemory.value s p := by
      have le := Nat.le_of_not_gt (mt UInt64.lt_iff_toNat_lt.mpr h)
      exact Nat.le_trans (Nat.mul_le_mul_left _ le) (Nat.le_add_left _ _)
    have := (Nat.le_div_iff_mul_le pos).mpr upper
    rw [answer,ite_eq_right (by unfold charge;omega)]

theorem whole (x : Nat) : (charge x 1000000000000 : Int) =
    Rivalt.Cash.atoms x ∧ (charge x 1000000000000 : Int) = -(-(x : Int) / Venue.Portfolio.unit) := by
  unfold charge Rivalt.Cash.atoms Rivalt.Cash.scale Venue.Portfolio.unit
  split <;> omega

theorem margin (x : Nat) : (charge x 10000000000 : Int) =
    ((x : Int) * Venue.Portfolio.quantum + 10000 * Venue.Portfolio.unit - 1) / (10000 * Venue.Portfolio.unit) := by
  unfold charge Venue.Portfolio.unit Venue.Portfolio.quantum
  split <;> omega

end Program.CollectCeiling
