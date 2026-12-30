import LaneCashSplit

namespace Program.LaneCashWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashDebt (used charge dust)
open CollectCharge (billed)
open WideMemory (value Fits Apart Stored)
open LaneCashGap (gap)
variable {s t u : SvmState} {ctx fraction : Ptr} {d : Nat}

structure Bill where
  atoms : Ptr
  left : Ptr
  extra : Ptr

def split (n g f : Ptr) : Bill :=
  if g == 0 then ⟨n,f,0⟩
  else if 1000000000000-g ≤ f then ⟨n-1,f-(1000000000000-g),0⟩
  else ⟨n,0,g+f⟩

theorem bounded {n g f : Ptr} (hc : n.toNat = billed d)
    (hg : g.toNat = gap d) :
    let y := split n g f
    y.atoms.toNat = charge d f.toNat ∧
    y.left.toNat + used d f.toNat = f.toNat ∧ y.extra.toNat = dust d f.toNat := by
  have max := (LaneCashGap.exactGap d).1
  have base : (1000000000000:Ptr).toNat = unit := rfl
  have one : (1:Ptr).toNat = 1 := rfl
  have z : (0:Ptr).toNat = 0 := rfl
  by_cases empty : g = 0
  · obtain ⟨a,b,c⟩ := LaneCashGap.full d f.toNat (by rw [← hg,empty]; rfl)
    simp [split,empty,a,b,c,hc]
  have nz : gap d ≠ 0 := by rw [← hg]; exact fun h => empty (UInt64.toNat_inj.mp h)
  have le : g ≤ (1000000000000:Ptr) := UInt64.le_iff_toNat_le.mpr (by omega)
  have r : (1000000000000-g).toNat = unit - gap d := by
    rw [UInt64.toNat_sub_of_le _ _ le,base,hg]
  simp only [split,beq_iff_eq,empty,ite_false]
  split
  · rename_i enough
    have ok := UInt64.le_iff_toNat_le.mp enough
    obtain ⟨a,b,c,pos⟩ := LaneCashGap.covered d f.toNat nz (by omega)
    have room : 1 ≤ n := UInt64.le_iff_toNat_le.mpr (by omega)
    rw [UInt64.toNat_sub_of_le _ _ room,UInt64.toNat_sub_of_le _ _ enough,z,a,b,c]
    omega
  · rename_i short
    have few : f.toNat < unit - gap d := by
      rw [← r]
      exact Nat.lt_of_not_ge (fun h => short (UInt64.le_iff_toNat_le.mpr h))
    obtain ⟨a,b,c,fit⟩ := LaneCashGap.short d f.toNat nz few
    have small : g.toNat + f.toNat < 2^64 := by unfold unit at fit;omega
    rw [UInt64.toNat_add,hg,Nat.mod_eq_of_lt (by omega),z,a,b,c,hc]
    omega

end Program.LaneCashWords
