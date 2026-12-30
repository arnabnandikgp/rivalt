import ReleaseFlowResult

namespace Program.ReleaseFlowRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseReorder ReleaseFlowTail

/-! Preserve attempted logs through the two late failures. The bank
state exposed by a refusal is always the pre-instruction state. -/
variable (h : Input s b ctx z mode o m p l keys x)
include h

theorem unused (n left right : Ptr)
    (ok : ReleaseCollectRow.host z.e z.domain.account.key p (initial z mode m) keys x = some out)
    (no : Cross.accountSet z.xs out.used = false) :
    ∃ u, tail b ctx n left right s = .err 6028 u ∧ traceOf u = traceOf (OwnerTriple.logged s out.logs) := by
  obtain ⟨u,stop,row⟩ := ReleaseCollectCheck.unused (st := initial z mode m) h.row rfl rfl ok no
  rw [ReleaseEnd.parts,ReleaseCollectCheck.entry,CollectSequence.refused stop]
  exact ⟨u,rfl,row.trace⟩

theorem late (n left right : Ptr) (mig : z.migration = some change)
    (ok : ReleaseCollectCheck.allowed z.e z.domain.account.key p z.xs (migrated change m) keys x out)
    (record : Transfer.next (word z.record 108) = some seq)
    (no : Transfer.next (word m 101) = none ∨
      Venue.Release.credit l (ReleasePayment.credit x).atoms.toNat = none) :
    ∃ u, tail b ctx n left right s = .err 6010 u ∧
      traceOf u = traceOf (OwnerTriple.logged s (out.logs ++ [z.event seq change])) := by
  have same := (order h.members h.distinct mig).2
  have input := ready h mig
  obtain ⟨t,step⟩ := (ReleaseCollectCheck.decision (st := migrated change m) input rfl same).mpr ⟨out,ok⟩
  obtain ⟨w,hit,row⟩ := ReleaseCollectCheck.receipt (st := migrated change m) input rfl same step
  have eq := Option.some.inj (hit.1.symm.trans ok.1)
  subst w
  have start := ReleaseFlowInputs.carry h (frame h row rfl) row
  obtain ⟨c,r,u,mc,inc,fail,trace⟩ := ReleaseAttempt.late start n left right
    ⟨change,mig⟩ ⟨seq,record⟩ no
  rw [mig] at mc
  rw [record] at inc
  cases mc
  cases inc
  rw [ReleaseEnd.parts,ReleaseCollectCheck.entry,CollectSequence.bind step]
  exact ⟨u,fail,trace.trans ((OwnerEmit.loggedTrace _ row.trace).trans (by simp [OwnerTriple.logged]))⟩

end Program.ReleaseFlowRefusal
