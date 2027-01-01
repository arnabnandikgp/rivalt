import FirmPrior
import MakerInitSpan

namespace Program.FirmScrub
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

open FirmDecode MakerRegionInput
variable {book x y : Bytes} {len prior : Ptr}

open FirmPrior

def write (x y : Bytes) := x.take (size x) ++ List.replicate (size y-size x) 0

theorem count (h : size x < size y) (cap : size y ≤ 1563) :
    ∃ n : Nat, 0 < n ∧ n ≤ 128 ∧ 12*n = size y-size x ∧
      (UInt64.ofNat (size y)-UInt64.ofNat (size x))/12 = UInt64.ofNat n := by
  have sub : UInt64.ofNat (size x) ≤ UInt64.ofNat (size y) := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
    omega
  refine ⟨(size y-size x)/12,?_,?_,?_,?_⟩
  · unfold size at *;omega
  · unfold size at *;omega
  · unfold size at *;omega
  · rw [← UInt64.toNat_inj,UInt64.toNat_div,UInt64.toNat_sub_of_le _ _ sub,
      UInt64.toNat_ofNat',UInt64.toNat_ofNat',UInt64.toNat_ofNat',
      show (12:Ptr).toNat = 12 by rfl,Nat.mod_eq_of_lt (by omega),
      Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]

theorem checked (im : BytesAt s (q+56) x) (fit : size x ≤ x.length)
    (new : size x ≤ 1563) (old : size y ≤ 1563)
    (apart : p.toNat+1750 ≤ (q+56).toNat) :
    ∃ t, save p q (UInt64.ofNat (size x)) (UInt64.ofNat (size y)) s = .ok () t ∧
      Chunk s t (p+187) (max (size x) (size y)) (write x y) := by
  have cap := (q+56).toNat_lt
  have pos : (p+187).toNat = p.toNat+187 := u64_add_ofNat_toNat_noWrap (k := 187) (by omega)
  have n : (UInt64.ofNat (size x)).toNat = size x := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have m : (UInt64.ofNat (size y)).toNat = size y := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have bytes := FundChunk.part im 0 (size x) (by omega) (by unfold size;omega)
  simp only [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.drop_zero] at bytes
  obtain ⟨t,run,c⟩ := MakerInitSpan.copy (p := p+187) bytes (UInt64.ofNat (size x))
    (by rw [List.length_take,Nat.min_eq_left fit,n]) (by omega) (.inl (by omega))
  rw [n] at c
  rw [save,MakerClock.bind run]
  have shorter : UInt64.ofNat (size x) < UInt64.ofNat (size y) ↔ size x < size y := by
    rw [UInt64.lt_iff_toNat_lt,n,m]
  by_cases h : size x < size y
  · obtain ⟨regions,positive,small,span,quo⟩ := count h old
    rw [ite_eq_left (shorter.mpr h),quo]
    have ptr : (p+187+UInt64.ofNat (size x)).toNat = (p+187).toNat+size x :=
      u64_add_ofNat_toNat_noWrap (by omega)
    obtain ⟨u,clear,z⟩ := FirmClear.exact t (p := p+187+UInt64.ofNat (size x)) (by omega)
      small positive
    refine ⟨u,clear,?_⟩
    have writes := c.join z rfl (by omega)
    rw [span,show size x + (size y-size x) = max (size x) (size y) by omega] at writes
    exact writes
  · rw [ite_eq_right (mt shorter.mp h)]
    refine ⟨t,rfl,?_⟩
    simpa only [write,Nat.sub_eq_zero_of_le (Nat.le_of_not_lt h),
      List.replicate_zero,List.append_nil,Nat.max_eq_left (Nat.le_of_not_lt h)] using c

end Program.FirmScrub
