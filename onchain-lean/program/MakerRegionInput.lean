import MakerRegionRule

namespace Program.MakerRegionInput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionStep

abbrev ptr (p : Ptr) (k : Nat) := p + UInt64.ofNat k

theorem step : baseWord (ptr p k) (UInt64.ofNat i) = ptr p (k+24*i) := by
  rw [baseWord,ptr,ptr,UInt64.ofNat_add,Nat.mul_comm,UInt64.ofNat_mul,UInt64.add_assoc]
  rfl

theorem before (pos : 0 < i) : ptr p (k+24*i)-24 = ptr p (k+24*(i-1)) := by
  have eq : k+24*i = k+24*(i-1)+24 := by omega
  rw [eq,ptr,UInt64.ofNat_add,← UInt64.add_assoc,show UInt64.ofNat 24 = 24 by rfl,UInt64.add_sub_cancel]

theorem inputs (im : BytesAt s p x) (width : k+192 ≤ x.length) (cap : count ≤ 8) (idx : i < 8)
    (prior : i < count → previous.toNat = MakerRegionRule.carry x k i) :
    let base := ptr p k
    let n := UInt64.ofNat i
    let r := baseWord base n
    MakerRegionRule.Input x k count i (initial s base n)
      (s.readU64 r) (s.readU64 (r+8)) (s.readU64 (r+16)) previous n (UInt64.ofNat count) := by
  have small : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have sz : (UInt64.ofNat count).toNat = count := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  simp only [step]
  refine ⟨small,sz,?_,?_,?_,?_,prior⟩
  · simp only [initial,step,beq_iff_eq,← UInt64.toNat_inj,small,show (0:Ptr).toNat = 0 by rfl,
      start]
    split
    · rfl
    · rw [before (by omega)]
      exact read64 im _ (by omega)
  · exact read64 im _ (by omega)
  · have eq : ptr p (k+24*i)+8 = ptr p (k+24*i+8) := by
      simp only [ptr,UInt64.ofNat_add,UInt64.add_assoc];rfl
    rw [eq]
    exact read64 im _ (by omega)
  · have eq : ptr p (k+24*i)+16 = ptr p (k+24*i+16) := by
      simp only [ptr,UInt64.ofNat_add,UInt64.add_assoc];rfl
    rw [eq]
    exact read64 im _ (by omega)

end Program.MakerRegionInput
