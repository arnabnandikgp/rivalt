import CancelFinishFrame

namespace Program.CancelFinishWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementIndividualAliasSearch (derive start)
open CollectView (View Effect)
open CollectSelected (Found)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {extra : List Raw} {used : List Key} {f : Found} {domain : Ptr}
open CancelPriorInput (checked data)
open CancelIsolatedPath (prior)
variable {r l : Ptr} {ip rec layout : Raw}

/-- A successful prior check leaves a usable account view even before
the order count is known. Charge the indexed branch its full cost. -/
theorem remain (h : CancelPriorInput.Input s ctx r a l ip rec layout)
    (view : View s ctx extra used)
    (op : prior ctx r a l s = .ok () u) :
    s.stackSp.toNat ≤ u.stackSp.toNat+384 ∧ ∃ keys, View u ctx extra keys := by
  rw [CancelPriorGate.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨t,first,step⟩ := op
  have d := data h first
  have hi := d.high
  have cap := d.limit
  have endAt := d.record.fits
  rw [d.recSize] at endAt
  have fr := (checked h).frame _ first
  have level := fr.level
  have := h.space
  have := h.low
  have := CancelPriorGate.cost s a
  obtain ⟨_,v,_,built,_,kept⟩ := PlacementBefore.success d.src (by omega) endAt
    (CollectView.advance view fr) cap (by omega) step
  have mid := (PlacementBefore.frame built cap).level
  have cost : PlacementBefore.cost ip ≤ 96 := by unfold PlacementBefore.cost;split <;> decide
  split at kept
  · obtain ⟨_,_,_,visit⟩ := kept
    have reached := visit.level
    exact ⟨by omega,_,visit.marked⟩
  · obtain ⟨rfl,post⟩ := kept
    exact ⟨by omega,_,post⟩

theorem extend {m n : Nat} (prior : GovernInput.Frame s t m) (fr : Effect t u ctx n)
    (high : ctx.toNat+40 ≤ s.stackSp.toNat) : GovernInput.Frame s u (m+n) := by
  have before := prior.level
  have level := fr.level
  refine ⟨by omega,?_,fr.trace.trans prior.trace⟩
  intro j ge
  exact (fr.keep j (by omega) (.inr (by omega))).trans (prior.keep j ge)

end Program.CancelFinishWindow
