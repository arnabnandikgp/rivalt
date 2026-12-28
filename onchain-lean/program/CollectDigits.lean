import CollectProof
import WideMemory

namespace Program.CollectDigits
open LeanSVM

/-! Four base-65536 digits of the low word. Each partial dividend
and partial quotient fits in one unsigned word. -/
def extend (a b : UInt64) : UInt64 := a * 65536 + b

theorem bounded (a b : UInt64) (ha : a.toNat < 2^48) (hb : b.toNat < 65536) :
    (extend a b).toNat = a.toNat * 65536 + b.toNat := by
  rw [extend,UInt64.toNat_add,UInt64.toNat_mul,show (65536 : UInt64).toNat = 65536 by rfl]
  omega

theorem small (a d : UInt64) (ha : a.toNat < 65536 * d.toNat) :
    (a/d).toNat < 65536 := by
  rw [UInt64.toNat_div]
  exact (Nat.div_lt_iff_lt_mul (by omega)).mpr ha

theorem next (a d b : UInt64) (pos : 0 < d.toNat) (bound : d.toNat ≤ 10^12)
    (hb : b.toNat < 65536) :
    (extend (a%d) b).toNat = a.toNat % d.toNat * 65536 + b.toNat ∧
    (extend (a%d) b).toNat < 65536 * d.toNat := by
  have := Nat.mod_lt a.toNat pos
  rw [bounded _ _ (by rw [UInt64.toNat_mod];omega) hb,UInt64.toNat_mod]
  exact ⟨rfl,by omega⟩

theorem low (x : UInt64) : (x &&& 65535).toNat = x.toNat % 65536 := by
  rw [UInt64.toNat_and]
  exact Nat.and_two_pow_sub_one_eq_mod _ 16

theorem top (x : UInt64) : (x >>> 48).toNat = x.toNat / 2^48 := by
  rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow];rfl

theorem second (x : UInt64) : ((x >>> 32) &&& 65535).toNat = x.toNat / 2^32 % 65536 := by
  rw [low,WideProof.high]

theorem third (x : UInt64) : ((x >>> 16) &&& 65535).toNat = x.toNat / 2^16 % 65536 := by
  rw [low,UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow];rfl

end Program.CollectDigits
