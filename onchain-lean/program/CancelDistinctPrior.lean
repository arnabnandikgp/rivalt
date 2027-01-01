import CancelDistinctPage

namespace Program.CancelDistinctPrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
variable {s u v z bank : SvmState} {ctx p len a : Ptr}
variable {xs : List SerializedAccSpec} {m n : Nat} {ip : Raw}
variable {r : Ptr}
open CancelDistinctWindow (Passive localStep)
open CancelAliasWindow (advance)
open CancelPriorInput (Input)
open CancelIsolatedPath (prior)
open PlacementMemberDecision (kind)
variable {l : Ptr} {rec layout : Raw}

/-- Carry the exact visit mask through both forms of the original tick
check, including the indexed read that can add a second slot. -/
theorem priorWindow (pass : Passive xs) (hi : ctx.toNat+424 ≤ bank.stackSp.toNat)
    (win : Window bank s p xs len ctx m) (h : Input s ctx r a l ip rec layout)
    (op : prior ctx r a l s = .ok () z) :
    ∃ n, n ≤ m+384 ∧ Window bank z p xs len ctx n := by
  rw [CancelPriorGate.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,first,last⟩ := op
  have data := CancelPriorInput.data h first
  have saved := advance win ((CancelPriorInput.checked h).frame _ first)
  have endAt := data.record.fits
  rw [data.recSize] at endAt
  obtain ⟨_,v,_,built,step⟩ := (PlacementMemberDecision.decision data.src
    (Nat.le_trans data.limit data.high) endAt).mp last
  have later := localStep saved hi (PlacementBefore.frame built data.limit)
  have cost := CancelPriorGate.cost s a
  by_cases live : kind ip = 1
  · rw [ite_eq_left live] at step
    rw [PlacementBefore.cost,ite_eq_left live] at later
    have x := win.view.frame.level
    have y := later.view.frame.level
    have space := h.space
    have visited := CancelDistinctPage.passed hi pass later (by omega) step
    exact ⟨_,by omega,visited⟩
  · rw [ite_eq_right live] at step
    cases step
    rw [PlacementBefore.cost,ite_eq_right live] at later
    exact ⟨_,by omega,later⟩

end Program.CancelDistinctPrior
