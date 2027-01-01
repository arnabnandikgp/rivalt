import CancelKeeperBalance

namespace Program.CancelKeeperFinish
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

theorem compare (ok : ∀ x ∈ xs, sound x = true) (len : xs.length ≤ 16) (cap : cash ≤ 10^15) :
    (decide (equity cash xs < 0) ||
      (exposed xs && !decide (weights xs * 100 < pack (equity cash xs)))) = true ↔
      breach cash xs := by
  rw [CancelHealth.exactTest ok,Bool.or_eq_true,Bool.and_eq_true,Bool.not_eq_true',
    decide_eq_true_eq,decide_eq_false_iff_not]
  have fit := (CancelHealth.range ok len cap).1
  by_cases neg : equity cash xs < 0
  · exact iff_of_true (.inl neg) (.inl neg)
  · have packed : pack (equity cash xs) = (equity cash xs).toNat := by unfold pack;omega
    rw [packed]
    have eq : (¬ weights xs * 100 < (equity cash xs).toNat) ↔
        equity cash xs ≤ (weights xs : Int)*100 := by omega
    rw [eq]

variable (h : Space p) (b : Balance s p cash xs)
    (ok : ∀ x ∈ xs, sound x = true) (len : xs.length ≤ 16) (cap : cash ≤ 10^15)
include h b ok len cap

/-- The only scratch write is the comparison threshold, including on a
failed health check. A flat, zero-equity portfolio fails with 6001. -/
theorem result :
    ∃ t, Frame s t p ∧ value t (p+80) = weights xs*100 ∧
      ((finish p (exposed xs) s = .ok () t ∧ breach cash xs) ∨
       (finish p (exposed xs) s = .err 6001 t ∧ ¬breach cash xs)) := by
  obtain ⟨fit,bound,_⟩ := CancelHealth.range ok len cap
  obtain ⟨u,op,out⟩ := WideOperation.times s (h.fit 5) p 100
  change WideMemory.Stored s u (p+80) ((value s p * 100) % 2^128) at out
  rw [b.weighted,Nat.mod_eq_of_lt (by omega)] at out
  have neg : value u (p+48) = pack (equity cash xs) :=
    (out.other (h.fit 3) (h.sep 5 3)).trans b.net
  refine ⟨u,h.step 5 out,out.eq,?_⟩
  erw [CancelKeeperTotals.finish,bind op,bind (PlacementDebit.signed neg fit),
    bind (WideOperation.less u (p+80) (p+48)),out.eq,neg]
  by_cases yes : breach cash xs
  · left
    rw [(compare ok len cap).mpr yes]
    exact ⟨rfl,yes⟩
  · right
    rw [Bool.eq_false_iff.mpr (mt (compare ok len cap).mp yes)]
    exact ⟨rfl,yes⟩

theorem admitted :
    (∃ t, finish p (exposed xs) s = .ok () t) ↔ breach cash xs := by
  obtain ⟨u,_,_,cases⟩ := result h b ok len cap
  rcases cases with ⟨op,yes⟩|⟨err,no⟩
  · exact iff_of_true ⟨u,op⟩ yes
  · simp [err,no]

end Program.CancelKeeperFinish
