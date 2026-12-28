import WideProof
import ActivateEntry

namespace Program.WideValue
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

/-! Interpret a pair of machine words as one unsigned integer.
All wrapping operations below preserve the residue modulo 2^128. -/

def join (lo hi : UInt64) : Nat := lo.toNat + 2^64 * hi.toNat

theorem bound (lo hi : UInt64) : join lo hi < 2^128 := by
  have := lo.toNat_lt
  have := hi.toNat_lt
  unfold join;omega

theorem add (a b c d : UInt64) :
    join (a+c) (b+d+(if a+c < a then 1 else 0)) = (join a b + join c d) % 2^128 := by
  have al := a.toNat_lt
  have ah := b.toNat_lt
  have cl := c.toNat_lt
  have ch := d.toNat_lt
  simp only [join,UInt64.toNat_add,UInt64.lt_iff_toNat_lt]
  split <;> simp only [UInt64.toNat_one,UInt64.toNat_zero] <;> omega

theorem sub (a b c d : UInt64) :
    join (a-c) (b-d-(if a < c then 1 else 0)) = (2^128+join a b-join c d) % 2^128 := by
  have al := a.toNat_lt
  have ah := b.toNat_lt
  have cl := c.toNat_lt
  have ch := d.toNat_lt
  simp only [join,UInt64.toNat_sub,UInt64.lt_iff_toNat_lt]
  split <;> simp only [UInt64.toNat_one,UInt64.toNat_zero] <;> omega

theorem neg (lo hi : UInt64) :
    join (0-lo) (0-hi-(if lo == 0 then 0 else 1)) = (2^128-join lo hi) % 2^128 := by
  have h := sub 0 0 lo hi
  have eq : (if lo == 0 then 0 else 1 : UInt64) = (if 0 < lo then 1 else 0) := by
    simp only [beq_iff_eq,← UInt64.toNat_inj,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero]
    split <;> split <;> first | rfl | omega
  rw [eq,h,show join 0 0 = 0 by rfl,Nat.add_zero]

theorem lt (a b c d : UInt64) :
    (b < d || (b == d && a < c)) = true ↔ join a b < join c d := by
  have al := a.toNat_lt
  have cl := c.toNat_lt
  simp only [Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,← UInt64.toNat_inj,
    UInt64.lt_iff_toNat_lt,join]
  omega

theorem zero (a b : UInt64) : ((a ||| b) == 0) = true ↔ join a b = 0 := by
  simp only [beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,UInt64.toNat_or,join]
  simp
  omega

theorem times (lo hi factor : UInt64) :
    join (lo*factor) (Wide.highProduct lo factor+hi*factor) =
      (join lo hi*factor.toNat) % 2^128 := by
  have mul := WideProof.product lo factor
  have high := (Wide.highProduct lo factor).toNat_lt
  have low := (lo*factor).toNat_lt
  rw [join,join,Nat.add_mul,Nat.mul_assoc,← mul,UInt64.toNat_add,UInt64.toNat_mul hi]
  omega

theorem shift (lo hi k : UInt64) :
    let low := (lo <<< 1) + k
    join low ((hi <<< 1) + (lo >>> 63) + (if low < k then 1 else 0)) =
      (2*join lo hi+k.toNat) % 2^128 := by
  have l := lo.toNat_lt
  have h := hi.toNat_lt
  have top := k.toNat_lt
  have double (a : UInt64) : (a <<< 1).toNat = a.toNat*2 % 2^64 := by
    rw [UInt64.toNat_shiftLeft,Nat.shiftLeft_eq];rfl
  have carry : (lo >>> 63).toNat = lo.toNat / 2^63 := by
    rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow];rfl
  simp only [join,UInt64.toNat_add,UInt64.lt_iff_toNat_lt,double,carry]
  split <;> simp only [UInt64.toNat_one,UInt64.toNat_zero] <;> omega

end Program.WideValue
