import MakerInitImage

namespace Program.MakerRegionPrice
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

def tests (first stop amount slope previous : Ptr) :=
  first < stop && stop <= 100000000 && previous <= amount &&
    amount <= 1000000 && slope <= 1000

def price (first stop amount slope : Ptr) :=
  amount + slope * (stop - first - 1)

theorem exact (guard : tests first stop amount slope previous = true) :
    (price first stop amount slope).toNat =
      amount.toNat + slope.toNat * (stop.toNat - first.toNat - 1) := by
  simp only [tests,Bool.and_eq_true,decide_eq_true_eq] at guard
  obtain ⟨⟨⟨⟨gt,limit⟩,_⟩,offset⟩,tick⟩ := guard
  have positive : first.toNat < stop.toNat := UInt64.lt_iff_toNat_lt.mp gt
  have cap : stop.toNat ≤ 100000000 := UInt64.le_iff_toNat_le.mp limit
  have cash : amount.toNat ≤ 1000000 := UInt64.le_iff_toNat_le.mp offset
  have step : slope.toNat ≤ 1000 := UInt64.le_iff_toNat_le.mp tick
  have bound := Nat.mul_le_mul step (show stop.toNat-first.toNat-1 ≤ 100000000 by omega)
  have diff : (stop-first).toNat = stop.toNat-first.toNat :=
    UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))
  have one : (1 : Ptr) ≤ stop-first :=
    UInt64.le_iff_toNat_le.mpr (by rw [diff];change 1 ≤ _;omega)
  rw [price,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_sub_of_le _ _ one,diff,
    show (1:Ptr).toNat = 1 by rfl,Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]

theorem permitted :
    (tests first stop amount slope previous = true ∧ price first stop amount slope ≤ 1000000) ↔
    first.toNat < stop.toNat ∧ stop.toNat ≤ 100000000 ∧ previous.toNat ≤ amount.toNat ∧
    amount.toNat ≤ 1000000 ∧ slope.toNat ≤ 1000 ∧
    amount.toNat + slope.toNat * (stop.toNat - first.toNat - 1) ≤ 1000000 := by
  have iff : tests first stop amount slope previous = true ↔
      first.toNat < stop.toNat ∧ stop.toNat ≤ 100000000 ∧ previous.toNat ≤ amount.toNat ∧
      amount.toNat ≤ 1000000 ∧ slope.toNat ≤ 1000 := by
    simp [tests,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,and_assoc]
  constructor
  · rintro ⟨valid,high⟩
    have bound : (price first stop amount slope).toNat ≤ 1000000 := UInt64.le_iff_toNat_le.mp high
    rw [exact valid] at bound
    have := iff.mp valid
    grind
  · intro h
    have guard := iff.mpr (by grind)
    exact ⟨guard,UInt64.le_iff_toNat_le.mpr (by rw [exact guard];exact h.2.2.2.2.2)⟩

end Program.MakerRegionPrice
