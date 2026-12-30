import ReleaseReceipt

namespace Program.ReleaseReject
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}

variable (h : ReleaseBridge.Input s t u i specs ix b ctx width w)
include h

theorem afterFailure {code : Ptr} (pay : w.amount (CashDecoded.amount ix) left right)
    (fail : ReleaseBalance.after b ctx left u = .err code v) : Release.entry i s = .err code v := by
  have total := h.linked.inputs.totals
  obtain ⟨available,op,_,eq⟩ := (ReleasePayment.decision total).mp pay
  have amount := congrArg Venue.Release.Payment.left eq
  change left = available-CashDecoded.amount ix at amount
  have link := h.linked
  have stop : Release.settle ctx (AccountView.dataPtr b.pos) (AccountView.dataPtr b.record)
      (AccountView.dataPtr b.layout) (CashDecoded.amount ix) t = .err code v := by
    unfold ReleaseBalance.after at fail
    rw [ReleaseSettle.run (ReleaseBalance.prepared link.inputs),CollectSequence.bind op,← amount,
      CollectSequence.refused fail]
  rw [ReleaseRoute.route link.serialized link.count link.req link.bytes,link.atSlots,ReleaseRoute.execute,
    CollectSequence.bind link.startOk,ReleaseRoute.paid,CollectSequence.refused stop]

theorem reserved (pay : w.amount (CashDecoded.amount ix) left right)
    (no : TickAfter.held w.p = false) :
    Release.entry i s = .err 6012 u ∧ traceOf u = traceOf s :=
  ⟨afterFailure h pay (TickAfter.reserved h.member.data no left),h.quiet⟩

theorem exhausted (pay : w.amount (CashDecoded.amount ix) left right)
    (go : TickAfter.held w.p = true) (full : word w.record 108 = 0xffffffffffffffff) :
    ∃ v, Release.entry i s = .err 6010 v ∧ traceOf v = traceOf s := by
  obtain ⟨v,step⟩ := ReleaseArrival.next h.resolved h.member pay go (h.destination _ _ pay go)
  exact ⟨v,afterFailure h pay (by rw [step.op,ite_eq_left full]),step.quiet.trans h.quiet⟩

theorem remainder (pay : w.amount (CashDecoded.amount ix) left right)
    (arrived : ReleaseBalance.after b ctx left u = .ok () v) :
    Release.entry i s = tail b ctx (CashDecoded.amount ix) left right v := by
  have link := h.linked
  have moved := (ReleaseBalance.agrees link.inputs).mpr ⟨pay,arrived⟩
  rw [ReleaseRoute.route link.serialized link.count link.req link.bytes,link.atSlots,ReleaseRoute.execute,
    CollectSequence.bind link.startOk,CollectSequence.bind moved]

theorem late (pay : w.amount (CashDecoded.amount ix) left right)
    (go : TickAfter.held w.p = true)
    (mig : (w.plan left).migration = some change)
    (ok : ReleaseCollectCheck.allowed w.e w.d.account.key w.p w.xs
      (ReleaseReorder.migrated change w.m) w.keys w.x out)
    (inc : Transfer.next (word w.record 108) = some seq)
    (no : Transfer.next (word w.m 101) = none ∨ Venue.Release.credit w.l (credit w.x).atoms.toNat = none) :
    ∃ y, Release.entry i s = .err 6010 y ∧
      traceOf y = traceOf (OwnerTriple.logged s (out.logs ++ [(w.plan left).event seq change])) := by
  obtain ⟨v,step⟩ := ReleaseBridge.backward h pay go inc
  obtain ⟨_,input⟩ := h.tail left right v pay step
  obtain ⟨y,failed,trace⟩ := ReleaseFlowRefusal.late input (CashDecoded.amount ix) left right mig ok inc no
  have quiet := (ReleaseBridge.forward h pay step).2.1
  exact ⟨y,(remainder h pay step).trans failed,trace.trans (ReleaseFlowResult.append _ quiet)⟩

theorem unused (pay : w.amount (CashDecoded.amount ix) left right)
    (go : TickAfter.held w.p = true) (inc : Transfer.next (word w.record 108) = some seq)
    (mig : (w.plan left).migration = some change)
    (ok : ReleaseCollectRow.host w.e w.d.account.key w.p (ReleaseReorder.migrated change w.m)
      w.keys w.x = some out)
    (no : Cross.accountSet w.xs out.used = false) :
    ∃ y, Release.entry i s = .err 6028 y ∧ traceOf y = traceOf (OwnerTriple.logged s out.logs) := by
  obtain ⟨v,step⟩ := ReleaseBridge.backward h pay go inc
  obtain ⟨mode,input⟩ := h.tail left right v pay step
  have ready := ReleaseFlowTail.ready input mig
  have same := (ReleaseReorder.order input.members input.distinct mig).2
  obtain ⟨y,failed,row⟩ := ReleaseCollectCheck.unused ready rfl same ok no
  have quiet := (ReleaseBridge.forward h pay step).2.1
  rw [remainder h pay step,ReleaseEnd.parts,ReleaseCollectCheck.entry,CollectSequence.refused failed]
  exact ⟨y,rfl,row.trace.trans (ReleaseFlowResult.append _ quiet)⟩

end Program.ReleaseReject
