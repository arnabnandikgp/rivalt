import ReleaseEnd

namespace Program.ReleaseAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents ReleaseRoute ReleaseBranch
open ReleaseEnd

/-! A late failure leaves the membership event on the attempted
trace. Rollback is the modeled bank projection from the original input. -/
variable {s t : SvmState} {b : Slots} {ctx n left right : Ptr} {z : Plan} {mode : Mode}
    {o m p l : Raw} {amount : Nat} (h : ReleaseCarry.Input s b ctx z mode o m p l amount)

include h in
theorem late (n left right : Ptr)
    (mig : ∃ out, z.migration = some out)
    (seq : ∃ seq, Transfer.next (word z.record 108) = some seq)
    (no : Transfer.next (word m 101) = none ∨ Venue.Release.credit l amount = none) :
    ∃ out rev u, z.migration = some out ∧ Transfer.next (word z.record 108) = some rev ∧
      ReleaseEnd.run b ctx n left right s = .err 6010 u ∧
      traceOf u = traceOf (OwnerTriple.logged s [z.event rev out]) := by
  obtain ⟨t,first⟩ := (ReleaseBranch.decision h.branch).mpr ⟨mig,seq⟩
  obtain ⟨out,rev,ok,inc,event⟩ := ReleaseBranch.receipt h.branch first
  have last := ReleaseFinish.finish (ReleaseCarry.money h event) left right n
  have failed : ∃ u, ReleaseFinish.run b.margin b.pos ctx (AccountView.dataPtr b.ledger) n left right t =
      .err 6010 u ∧ traceOf u = traceOf t := by
    cases a : Transfer.next (word m 101) with
    | none => rw [a] at last;exact last
    | some k =>
      have empty := no.resolve_left (by rw [a];simp)
      rw [a,empty] at last
      exact last
  obtain ⟨u,refused,trace⟩ := failed
  exact ⟨out,rev,u,ok,inc,by rw [ReleaseEnd.run,CollectSequence.bind first,refused],trace.trans event.trace⟩

include h in
theorem rollback (n left right : Ptr) (bank : SvmState) (no : ¬ allowed z m l amount) :
    OwnerReceipt.visible bank (ReleaseEnd.run b ctx n left right s) = bank := by
  cases op : ReleaseEnd.run b ctx n left right s with
  | err => rfl
  | ok => exact False.elim (no ((ReleaseEnd.decision h n left right).mp ⟨_,op⟩))

include h in
theorem tail (collect : ReleaseEnd.collect b ctx t = .ok () s) (n left right : Ptr) :
    (∃ u, ReleaseRoute.tail b ctx n left right t = .ok () u) ↔ allowed z m l amount := by
  rw [ReleaseEnd.parts,CollectSequence.bind collect,ReleaseEnd.decision h]

end Program.ReleaseAttempt
