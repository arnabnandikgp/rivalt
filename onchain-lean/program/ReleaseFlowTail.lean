import ReleaseFlowInputs

namespace Program.ReleaseFlowTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseReorder

/-! Obtain migration from the original collection and its frame.
Then relate that same collection to the host's post-migration table. -/
def allowed (z : Plan) (m p l : Raw) (keys : RiskWire.Keys) (x : Row)
    (change : Venue.Tick.Change) (out : Cross.Stage) (seq rev : Ptr) (ledger : Raw) : Prop :=
  z.migration = some change ∧
  ReleaseCollectCheck.allowed z.e z.domain.account.key p z.xs (migrated change m) keys x out ∧
  Venue.Release.credit l (ReleasePayment.credit x).atoms.toNat = some ledger ∧
  Transfer.next (word z.record 108) = some seq ∧ Transfer.next (word m 101) = some rev

structure Post (s u : SvmState) (b : Slots) (ctx n left right : Ptr) (z : Plan)
    (mode : Mode) (o m p l : Raw) (keys : RiskWire.Keys) (x : Row) (change : Venue.Tick.Change)
    (out : Cross.Stage) (seq rev : Ptr) (ledger : Raw) : Prop where
  accepted : allowed z m p l keys x change out seq rev ledger
  progress : ∃ t, RowPost s t b ctx z p l keys x (migrated change m) out ∧
    ReleaseEnd.Post t u b ctx n left right z mode o m (settledPosition p x) l
      (ReleasePayment.credit x).atoms.toNat change seq rev ledger

variable (h : Input s b ctx z mode o m p l keys x)
include h

theorem ready (ok : z.migration = some change) :
    ReleaseCollectRow.Ready s ctx (AccountView.dataPtr b.pos) (ctx+160) (AccountView.dataPtr b.ledger)
      z.e z.domain.account.key p l z.xs keys (migrated change m).used x := by
  have eq := (order h.members h.distinct ok).1
  simp only [migrated,eq]
  exact h.row

theorem receipt (op : tail b ctx n left right s = .ok () u) :
    ∃ change out seq rev ledger, Post s u b ctx n left right z mode o m p l keys x change out seq rev ledger := by
  rw [ReleaseEnd.parts,bind_ok_iff] at op
  obtain ⟨⟨⟩,t,collect,last⟩ := op
  rw [ReleaseCollectCheck.entry] at collect
  obtain ⟨before,_,row⟩ := ReleaseCollectCheck.receipt (st := initial z mode m) h.row rfl rfl collect
  have start := ReleaseFlowInputs.carry h (frame h row rfl) row
  obtain ⟨change,seq,rev,ledger,post⟩ := ReleaseEnd.receipt start last
  have same := (order h.members h.distinct post.migration).2
  obtain ⟨out,paid,receipt⟩ := ReleaseCollectCheck.receipt (st := migrated change m)
    (ready h post.migration) rfl same collect
  exact ⟨change,out,seq,rev,ledger,⟨post.migration,paid,post.credit,post.recordSeq,post.parentSeq⟩,t,receipt,post⟩

theorem decision (n left right : Ptr) :
    (∃ u, tail b ctx n left right s = .ok () u) ↔
      ∃ change out seq rev ledger, allowed z m p l keys x change out seq rev ledger := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨c,w,j,k,raw,post⟩ := receipt h op
    exact ⟨c,w,j,k,raw,post.accepted⟩
  · rintro ⟨c,w,j,k,raw,mig,ok,credit,inc,bump⟩
    have same := (order h.members h.distinct mig).2
    have ready' := ready h mig
    obtain ⟨t,step⟩ := (ReleaseCollectCheck.decision (st := migrated c m) ready' rfl same).mpr ⟨w,ok⟩
    obtain ⟨_,_,row⟩ := ReleaseCollectCheck.receipt (st := migrated c m) ready' rfl same step
    have start := ReleaseFlowInputs.carry h (frame h row rfl) row
    rw [ReleaseEnd.parts,ReleaseCollectCheck.entry,CollectSequence.bind step,ReleaseEnd.decision start]
    exact ⟨⟨c,mig⟩,⟨j,inc⟩,⟨k,bump⟩,raw,credit⟩

theorem rollback (n left right : Ptr) (bank : SvmState)
    (no : ¬ ∃ change out seq rev ledger, allowed z m p l keys x change out seq rev ledger) :
    OwnerReceipt.visible bank (tail b ctx n left right s) = bank := by
  cases op : tail b ctx n left right s with
  | err => rfl
  | ok => exact False.elim (no ((decision h n left right).mp ⟨_,op⟩))

end Program.ReleaseFlowTail
