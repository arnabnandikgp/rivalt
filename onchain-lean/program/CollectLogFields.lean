import CollectLog

namespace Program.CollectLogFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio

/-! Reconstructing the source bytes does not require a sign
assumption. The old checkpoint and funding may be negative. -/
theorem field (data : Bytes) (i n : Nat) (h : i+n ≤ data.length) :
    Wire.read data i n < 256^n ∧ (data.drop i).take n = encode n (Wire.read data i n) := by
  have len : ((data.drop i).take n).length = n := by simp;omega
  obtain ⟨lt,eq⟩ := Output.recover ((data.drop i).take n)
  rw [len] at lt eq
  exact ⟨lt,eq.symm⟩

theorem signed (data : Bytes) (i n : Nat) (h : i+n ≤ data.length) :
    (data.drop i).take n = Cross.enc n (RiskWire.signed data i n) := by
  obtain ⟨lt,eq⟩ := field data i n h
  have le : (Wire.read data i n : Int) < 256^n := by
    have bound := Int.ofNat_lt.mpr lt
    rw [Int.natCast_pow] at bound
    exact bound
  rw [eq,Cross.enc,RiskWire.signed]
  split <;> simp only [Int.sub_emod_right,Int.emod_eq_of_lt (Int.natCast_nonneg _) le,Int.toNat_natCast]

theorem pair (data : Bytes) (i a b : Nat) (h : i+a+b ≤ data.length) :
    (data.drop i).take (a+b) =
      Cross.enc a (RiskWire.signed data i a) ++ Cross.enc b (RiskWire.signed data (i+a) b) := by
  rw [← signed data i a (by omega),← signed data (i+a) b h,← List.drop_drop,
    List.take_add]

theorem slot (m : Raw) (i : Nat) (h : 154+96*i+76 ≤ m.data.length) :
    let xs := m.data.drop (154+96*i)
    let leg := RiskWire.readLeg m i
    xs.take 4 = encode 4 (RiskWire.marketAt m i).toNat ∧
    (xs.drop 4).take 24 = Cross.enc 8 leg.q ++ Cross.enc 16 leg.basis ∧
    (xs.drop 44).take 32 = Cross.enc 16 leg.trading ++ Cross.enc 16 leg.funding ∧
    (xs.drop 28).take 16 = Cross.enc 16 leg.checkpoint := by
  simp only [RiskWire.readLeg,List.drop_drop]
  refine ⟨?_,?_,?_,signed _ _ _ (by omega)⟩
  · obtain ⟨lt,eq⟩ := field m.data (154+96*i) 4 (by omega)
    rw [RiskWire.marketAt,UInt32.toNat_ofNat',Nat.mod_eq_of_lt (by exact lt),eq]
  · simpa only [Nat.add_assoc] using pair m.data (154+96*i+4) 8 16 (by omega)
  · simpa only [Nat.add_assoc] using pair m.data (154+96*i+44) 16 16 (by omega)

end Program.CollectLogFields
