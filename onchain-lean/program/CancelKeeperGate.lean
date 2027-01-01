import CancelKeeperFinish
import CancelKeeperRow
import PlaceVector

namespace Program.CancelKeeperGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (sound)
open CollectContribution (gross price)
variable {x : Row} {xs : List Row} {cash : Nat}

open PlacementArea (Space Frame Layout)
open WideMemory (value)
open WideDivide (pack)
open CollectSequence (bind)
open CancelHealth (equity exposed weight weights claim breach)
variable {s t : SvmState} {p a slot n m r : Ptr} {short : Bool}
open CancelKeeperBalance (Balance Input)
open CancelKeeperTotals (finish)

open CancelKeeperRow (session assess)
variable {ma : Raw} {amount total : Ptr} {sorted : Bool}

abbrev live (ma : Raw) := word ma (PlaceIndex.start (PlaceIndex.count ma)) ≠ 0

theorem checkedSession (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
    (small : PlaceIndex.count ma ≤ 16) :
    session p s = if live ma then .ok () s else .err 6001 s := by
  rw [CancelKeeperRow.session,bind (RouteRule.intLoad ..),
    bind (PlaceVector.session im len _ (PlaceVector.countAt im len) small)]
  by_cases h : live ma
  · rw [ite_eq_left h,show (word ma (PlaceIndex.start (PlaceIndex.count ma)) != 0) = true
      from bne_iff_ne.mpr h]
    rfl
  · rw [ite_eq_right h,show (word ma (PlaceIndex.start (PlaceIndex.count ma)) != 0) = false
      from Bool.eq_false_iff.mpr (mt bne_iff_ne.mp h)]
    rfl

def valid (amount total : Ptr) (sorted : Bool) :=
  amount.toNat ≤ 10^15 ∧ total.toNat ≤ amount.toNat ∧ sorted = true

theorem enough :
    (decide (amount ≤ 1000000000000000) && decide (total ≤ amount) && sorted) = true ↔
      valid amount total sorted := by
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    show (1000000000000000 : Ptr).toNat = 10^15 by rfl,valid,and_assoc]

theorem invalid (no : ¬valid amount total sorted) :
    assess p amount total sorted (exposed xs) s = .err 6027 s := by
  rw [assess,Bool.eq_false_iff.mpr (mt enough.mp no)]
  rfl

variable (h : Space p) (b : Balance s p amount.toNat xs)
    (ok : ∀ x ∈ xs, sound x = true) (len : xs.length ≤ 16)
include h b ok len

theorem eligible :
    (∃ t, assess p amount total sorted (exposed xs) s = .ok () t) ↔
      valid amount total sorted ∧ breach amount.toNat xs := by
  by_cases yes : valid amount total sorted
  · rw [and_iff_right yes,← CancelKeeperFinish.admitted h b ok len yes.1]
    simp only [assess,enough.mpr yes]
    rfl
  · simp [invalid yes,yes]

theorem applied (op : assess p amount total sorted (exposed xs) s = .ok () t) :
    valid amount total sorted ∧ breach amount.toNat xs ∧ Frame s t p := by
  obtain ⟨yes,hit⟩ := (eligible h b ok len).mp ⟨t,op⟩
  obtain ⟨u,fr,_,out⟩ := CancelKeeperFinish.result h b ok len yes.1
  rw [assess,enough.mpr yes] at op
  change CancelKeeperTotals.finish p (exposed xs) s = .ok () t at op
  rcases out with ⟨eq,_⟩|⟨_,no⟩
  · rw [eq] at op
    cases op
    exact ⟨yes,hit,fr⟩
  · exact False.elim (no hit)

end Program.CancelKeeperGate
