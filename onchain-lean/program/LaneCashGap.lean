import LaneCash
import LaneCashConservation
import CollectCost

namespace Program.LaneCashGap
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashDebt (used charge dust)
open CollectCharge (billed)
open WideMemory (value Fits Apart Stored)

def gap (d : Nat) := billed d * unit - d

theorem exactGap (d : Nat) :
    gap d < unit ∧ gap d + d = billed d * unit ∧
    (gap d = 0 ↔ d % unit = 0) ∧
    (gap d ≠ 0 → unit - gap d = d % unit ∧ 0 < billed d) := by
  unfold gap billed CollectCeiling.charge unit
  split <;> omega

theorem full (d f : Nat) (z : gap d = 0) :
    charge d f = billed d ∧ used d f = 0 ∧ dust d f = 0 := by
  have h := (exactGap d).2.2.1.mp z
  obtain ⟨u,c,s⟩ := LaneCashDebt.noRounding d f h
  refine ⟨?_,u,s⟩
  rw [c]
  unfold billed CollectCeiling.charge
  simp [show d % 1000000000000 = 0 from h]

theorem covered (d f : Nat) (nz : gap d ≠ 0) (le : unit - gap d ≤ f) :
    charge d f = billed d - 1 ∧ used d f = unit - gap d ∧ dust d f = 0 ∧ 0 < billed d := by
  obtain ⟨r,pos⟩ := (exactGap d).2.2.2 nz
  have ne := mt (exactGap d).2.2.1.mpr nz
  rw [r] at le ⊢
  refine ⟨?_,Nat.min_eq_left le,(LaneCashDebt.allocation d f).2.2.mpr le,pos⟩
  rw [LaneCashDebt.chargeCases,ite_eq_right (Nat.not_lt_of_ge le)]
  change d / unit = d / unit + (if d % unit = 0 then 0 else 1) - 1
  rw [ite_eq_right ne,Nat.add_sub_cancel]

theorem short (d f : Nat) (nz : gap d ≠ 0) (lt : f < unit - gap d) :
    charge d f = billed d ∧ used d f = f ∧ dust d f = gap d + f ∧ gap d + f < unit := by
  have r := (exactGap d).2.2.2 nz
  have ne := mt (exactGap d).2.2.1.mpr nz
  have small : f < d % unit := by omega
  have eq : charge d f = billed d := by
    rw [LaneCashDebt.chargeCases,ite_eq_left small]
    change d / unit + 1 = d / unit + (if d % unit = 0 then 0 else 1)
    rw [ite_eq_right ne]
  have u : used d f = f := Nat.min_eq_right (Nat.le_of_lt small)
  have accounting := (LaneCashDebt.allocation d f).1
  rw [eq,u] at accounting
  have g := (exactGap d).2.1
  exact ⟨eq,u,by omega,by omega⟩

theorem tooLarge {m y : LaneCashMove.Funds} {n : Nat} {x : Portfolio.Row} {p : LaneCashHealth.Policy}
    (high : 2^64 ≤ billed (Portfolio.due x).toNat) :
    LaneCashMove.release m n x p ≠ some y := by
  intro ok
  obtain ⟨_,_,funded,_,enough,_⟩ := LaneCashMove.outgoing.mp ok
  have cap := ((LaneCashHealth.funded_iff _ _).mp funded).1
  rw [LaneCashDebt.chargeCases] at enough
  unfold limit at cap
  unfold billed CollectCeiling.charge at high
  unfold unit at enough
  split at high <;> split at enough <;> omega

end Program.LaneCashGap
