import MakerQuoteWord

namespace Program.MakerQuoteSlice
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
open MakerQuoteWord (word)
open MakerQuoteArea (point)
open MakerQuoteRule (area)
variable {x : Bytes} {k i c : Nat} {u v a r q : Ptr}

def sum (u v a r q : Ptr) :=
  let stop := if q < v then q else v
  let n := stop-u
  if stop ≤ u then 0 else n*a + r*n*(n-1)/2

def atPoint (u v a r q : Ptr) :=
  if q ≥ v then 0 else if q < u then 0 else a+r*(q-u)

theorem progression (n a r : Ptr) (pos : 0 < n.toNat) (width : n.toNat ≤ 100000000)
    (bound : a.toNat ≤ 1000000) (rate : r.toNat ≤ 1000) :
    (n*a + r*n*(n-1)/2).toNat =
      n.toNat*a.toNat + r.toNat*n.toNat*(n.toNat-1)/2 := by
  have len := Nat.mul_le_mul width bound
  have first := Nat.mul_le_mul rate width
  have next := Nat.mul_le_mul first (show n.toNat-1 ≤ 100000000 by omega)
  have le : (1:Ptr) ≤ n := UInt64.le_iff_toNat_le.mpr pos
  rw [UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_div,UInt64.toNat_mul,
    UInt64.toNat_mul,UInt64.toNat_sub_of_le _ _ le,show (1:Ptr).toNat = 1 by rfl,
    show (2:Ptr).toNat = 2 by rfl]
  simp only [Nat.mod_eq_of_lt (show n.toNat*a.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt (show r.toNat*n.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt (show r.toNat*n.toNat*(n.toNat-1) < 2^64 by omega)]
  omega

theorem interval (lad : Ladder x k c) (idx : i < 8)
    (startAt : u.toNat = start x k i) (stop : v.toNat = (region x k i).stop)
    (price : a.toNat = (region x k i).offset) (slope : r.toNat = (region x k i).slope)
    (q : Ptr) :
    (sum u v a r q).toNat = area x k q.toNat i := by
  let w := if q < v then q else v
  have endAt : w.toNat = min q.toNat (region x k i).stop := by
    rw [← stop]
    simp only [w,UInt64.lt_iff_toNat_lt]
    split <;> omega
  change (if w ≤ u then (0:Ptr) else (w-u)*a + r*(w-u)*(w-u-1)/2).toNat = _
  unfold area
  dsimp only
  rw [← endAt,← startAt,← price,← slope]
  split
  · next le =>
    have := UInt64.le_iff_toNat_le.mp le
    simp [Nat.sub_eq_zero_of_le this]
  · next gt =>
    have positive : u.toNat < w.toNat := by rw [UInt64.le_iff_toNat_le] at gt;omega
    have used : i < c := by
      by_cases hi : i < c
      · exact hi
      have zero := lad.2 i idx
      rw [ite_eq_right hi] at zero
      rw [zero] at endAt
      simp at endAt
      omega
    have active := MakerQuoteSpread.active lad used
    have bound := active.2.1
    have offset := active.2.2.2.1
    have rate := active.2.2.2.2.1
    have n := UInt64.toNat_sub_of_le w u (UInt64.le_iff_toNat_le.mpr (Nat.le_of_lt positive))
    rw [progression _ _ _ (by omega) (by omega) (by omega) (by omega),n]

theorem marginal (startAt : u.toNat = start x k i) (stop : v.toNat = (region x k i).stop)
    (price : a.toNat = (region x k i).offset) (slope : r.toNat = (region x k i).slope)
    (q : Ptr) : atPoint u v a r q = UInt64.ofNat (point x k q.toNat i) := by
  simp only [atPoint,point,MakerQuoteArea.rate,← startAt,← stop,← price,← slope,ge_iff_le,
    UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt]
  split
  · rw [ite_eq_right (by omega)];rfl
  · split
    · rw [ite_eq_right (by omega)];rfl
    · rw [ite_eq_left (by omega),UInt64.ofNat_add,UInt64.ofNat_mul,
        ← UInt64.toNat_sub_of_le q u (UInt64.le_iff_toNat_le.mpr (by omega))]
      simp only [UInt64.ofNat_toNat]

end Program.MakerQuoteSlice
