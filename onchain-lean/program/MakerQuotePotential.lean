import MakerQuoteGrid

namespace Program.MakerQuotePotential
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteSkew (total)
open MakerQuoteWord (word)
variable {d x u : Ptr} {s : SvmState}

def units (d u : Ptr) : Ptr :=
  let q := d/u
  if q == 0 then 0 else u*q*(q-1)/2+q*(d-q*u)

theorem amount (bound : d.toNat ≤ 300000000) :
    (units d u).toNat = total u.toNat d.toNat := by
  let n := d.toNat/u.toNat
  have size : n ≤ 300000000 := Nat.le_trans (Nat.div_le_self _ _) bound
  have terms := Nat.div_add_mod d.toNat u.toNat
  change u.toNat*n+d.toNat%u.toNat = d.toNat at terms
  have prod : u.toNat*n ≤ 300000000 := by omega
  have width := Nat.mul_le_mul prod (show n-1 ≤ 300000000 by omega)
  have tail := Nat.mul_le_mul size (show d.toNat%u.toNat ≤ 300000000 by omega)
  have q : (d/u).toNat = n := UInt64.toNat_div d u
  simp only [units]
  split
  · next z =>
    have e : d.toNat/u.toNat = 0 := by rw [← UInt64.toNat_div,beq_iff_eq.mp z];rfl
    simp [total,e]
  · next nz =>
    have pos : (1:Ptr) ≤ d/u := by
      rw [UInt64.le_iff_toNat_le]
      simp only [beq_iff_eq,← UInt64.toNat_inj,show (0:Ptr).toNat = 0 by rfl] at nz
      change 1 ≤ _
      omega
    have mul : (d/u*u).toNat = u.toNat*n := by
      rw [UInt64.toNat_mul,q,Nat.mul_comm,Nat.mod_eq_of_lt (by omega)]
    have diff : (d-d/u*u).toNat = d.toNat%u.toNat := by
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by rw [mul];omega)),mul]
      omega
    rw [UInt64.toNat_add,UInt64.toNat_div,UInt64.toNat_mul,UInt64.toNat_mul,
      UInt64.toNat_sub_of_le _ _ pos,UInt64.toNat_mul,diff,q,
      show (1:Ptr).toNat = 1 by rfl,show (2:Ptr).toNat = 2 by rfl]
    change _ = u.toNat*n*(n-1)/2 + n*(d.toNat%u.toNat)
    simp only [Nat.mod_eq_of_lt (show u.toNat*n < 2^64 by omega),
      Nat.mod_eq_of_lt (show u.toNat*n*(n-1) < 2^64 by omega),
      Nat.mod_eq_of_lt (show n*(d.toNat%u.toNat) < 2^64 by omega)]
    omega

def distance (x : Ptr) := if x ≥ 200000000 then x-200000000 else 200000000-x

theorem absolute (x : Ptr) :
    (distance x).toNat = ((x.toNat : Int)-200000000).natAbs := by
  have fixed : (200000000:Ptr).toNat = 200000000 := rfl
  unfold distance
  split
  · next h =>
    rw [UInt64.toNat_sub_of_le _ _ h,fixed]
    have low : 200000000 ≤ x.toNat := UInt64.le_iff_toNat_le.mp h
    omega
  · next h =>
    have le : x ≤ 200000000 := UInt64.le_iff_toNat_le.mpr (by rw [ge_iff_le,UInt64.le_iff_toNat_le] at h;omega)
    rw [UInt64.toNat_sub_of_le _ _ le,fixed]
    have high : x.toNat ≤ 200000000 := UInt64.le_iff_toNat_le.mp le
    omega

theorem run (bound : x.toNat ≤ 500000000) (pos : 0 < u.toNat) (s : SvmState) :
    MakerQuoteMath.potential x u s =
      .ok (word (total u.toNat ((x.toNat : Int)-200000000).natAbs)) s := by
  have nonzero : (u != 0) = true := by
    rw [bne_iff_ne];intro he;rw [he,show (0:Ptr).toNat = 0 by rfl] at pos;omega
  have size : (distance x).toNat ≤ 300000000 := by rw [absolute];omega
  rw [← absolute,← amount size,MakerQuoteWord.unsigned]
  rw [MakerQuoteMath.potential,nonzero,MakerClock.bind (show
    SolanaM.require true 6004 s = .ok () s by rfl)]
  simp only [units,distance]
  split <;> split <;> rfl

end Program.MakerQuotePotential
