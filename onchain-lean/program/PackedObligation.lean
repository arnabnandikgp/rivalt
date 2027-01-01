import PackedPlan

namespace Program.PackedObligation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Active)
open OrderRights (Claim reserved)
open PackedRule (orderId valid indices claims explains indexed reconciled)
variable {ma ip : Raw} {other : Row} {rt : StartRule.Runtime} {number : UInt8} {n : Nat}

theorem empty : reconciled rt ma ip number [] = true ↔
    read ip.data 145 4 = 0 ∧ word ip 137 = 0 := by
  simp only [reconciled,decide_eq_true_eq,explains,reserved,List.length_nil,List.map_nil,
    List.sum_nil,← UInt64.toNat_inj,UInt64.toNat_zero]
  exact ⟨fun h => ⟨h.1.symm,h.2.symm⟩,fun h => ⟨h.1.symm,h.2.symm⟩⟩

theorem sibling : reconciled rt ma ip number [other] = true ↔
    indexed rt ma ip other.raw number ∧ (∀ j ∈ indices other.raw, valid other.raw j) ∧
    explains ip (claims other.raw) := by
  simp only [reconciled,decide_eq_true_eq,List.all_eq_true]

theorem explained (ok : reconciled rt ma ip number [other] = true) :
    (indices other.raw).length = read ip.data 145 4 ∧ read ip.data 145 4 ≤ 16 ∧
    reserved (claims other.raw) = (word ip 137).toNat ∧ reserved (claims other.raw) < 2^64 := by
  obtain ⟨_,_,count,held⟩ := sibling.mp ok
  rw [claims,List.length_map] at count
  have len : (indices other.raw).length ≤ 16 :=
    Nat.le_trans (List.length_filter_le ..) (by rw [List.length_range];exact Nat.le_refl _)
  exact ⟨count,by omega,held,by rw [held];exact UInt64.toNat_lt _⟩

theorem unique (ok : reconciled rt ma ip number [other] = true) :
    ((claims other.raw).map Claim.id).Nodup := by
  have check := (sibling.mp ok).2.1
  have slots : (indices other.raw).Nodup := List.nodup_range.filter _
  rw [claims,List.map_map,List.Nodup,List.pairwise_map]
  apply List.Pairwise.imp_of_mem _ slots
  intro i j im jm diff
  have left := (check i im).2.1.2.2.2.2.2
  have right := (check j jm).2.1.2.2.2.2.2
  change orderId other.raw i ≠ orderId other.raw j
  intro same
  rw [same] at left
  exact diff (by omega)

/-- A zero reservation total alone is insufficient to initialize the first
page. Each zero-hold live row still contributes an order. -/
theorem zeroHeld (ok : reconciled rt ma ip number [other] = true)
    (bit : n < 16) (used : (Active other.raw).testBit n = true) :
    0 < read ip.data 145 4 ∧ reconciled rt ma ip number [] = false := by
  have hit : n ∈ indices other.raw := List.mem_filter.mpr ⟨List.mem_range.mpr bit,used⟩
  have pos := List.length_pos_of_mem hit
  rw [(explained ok).1] at pos
  exact ⟨pos,Bool.eq_false_iff.mpr (fun h => (Nat.ne_of_gt pos) (empty.mp h).1)⟩

end Program.PackedObligation
