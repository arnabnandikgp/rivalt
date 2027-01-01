import RankOrder

namespace Program.RankKeys
open LeanSVM LeanSVM.Verify
open RankOffer (bit size first better)
variable {buy : Bool} {p r a b c x y z : Ptr}

open RankOrder (beats)

def active (a : Ptr) : Nat := if a.toNat = 0 then 0 else 1
def legs (a b c : Ptr) : Nat := active a + active b + active c

def keys (buy : Bool) (p a b c : Ptr) : List Nat :=
  [if buy then 2^64 - p.toNat else p.toNat, 3 - legs a b c,
    active a, active b, active c, a.toNat, b.toNat, c.toNat]

theorem bitValue (a : Ptr) : (bit a).toNat = active a := by
  by_cases h : a = 0
  · subst a;decide
  · have h' : a.toNat ≠ 0 := by simpa [← UInt64.toNat_inj] using h
    simp [bit,h,active,h']

theorem limit (a : Ptr) : active a ≤ 1 := by
  unfold active
  split <;> decide

theorem bound (a b c : Ptr) : legs a b c ≤ 3 :=
  Nat.add_le_add (Nat.add_le_add (limit a) (limit b)) (limit c)

theorem count (a b c : Ptr) : (size a b c).toNat = legs a b c := by
  have h := bound a b c
  unfold legs at h
  simp only [size,legs,UInt64.toNat_add,bitValue]
  rw [Nat.mod_eq_of_lt (show active a + active b < 2^64 by omega),Nat.mod_eq_of_lt (by omega)]

theorem firstIff {more : Bool} :
    first a b more = true ↔ b.toNat < a.toNat ∨ a.toNat = b.toNat ∧ more = true := by
  simp only [first,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,gt_iff_lt,
    UInt64.lt_iff_toNat_lt,← UInt64.toNat_inj]

theorem correct : better buy p r a b c x y z = true ↔
    beats (keys buy p a b c) (keys buy r x y z) := by
  have h := bound a b c
  have k := bound x y z
  have price := p.toNat_lt
  have old := r.toNat_lt
  have legsLt : 3 - legs x y z < 3 - legs a b c ↔ legs a b c < legs x y z := by omega
  have legsEq : 3 - legs a b c = 3 - legs x y z ↔ legs x y z = legs a b c := by omega
  have priceLt : 2^64 - r.toNat < 2^64 - p.toNat ↔ p.toNat < r.toNat := by omega
  have priceEq : 2^64 - p.toNat = 2^64 - r.toNat ↔ r.toNat = p.toNat := by omega
  cases buy <;> simp only [better,keys,beats,Bool.false_eq_true,ite_false,ite_true,firstIff,
    count,bitValue,decide_eq_true_eq,gt_iff_lt,UInt64.lt_iff_toNat_lt,and_false,or_false,
    legsLt,legsEq,priceLt,priceEq]

end Program.RankKeys
