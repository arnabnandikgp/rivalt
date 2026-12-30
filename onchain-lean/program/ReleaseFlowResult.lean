import ReleaseFlowWrite

namespace Program.ReleaseFlowResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseReorder ReleaseFlowBank ReleaseFlowWrite

def pageImages (mode : Mode) (u : SvmState) (z : Plan) (out : Cross.Stage) : Prop :=
  match mode with
  | .inactive => True
  | .indexed a dest cap =>
    ∃ c d, RiskWire.lookup out.remaining a.raw.account.key = some (source a dest c d) ∧
      RiskWire.lookup out.remaining dest.raw.account.key = some (final a dest c d) ∧
      BytesAt u a.p (source a dest c d).data ∧ BytesAt u dest.p (final a dest c d).data ∧
      TickAccounting.Balance a dest c d (TickRule.generation z.record) cap

def position (p : Raw) (x : Row) (left : Ptr) :=
  {p with data := put (write64 p.data 45 left) 81 (CollectCopy.body x)}

def events (z : Plan) (change : Venue.Tick.Change) (out : Cross.Stage) (o m p : Raw)
    (seq rev n left right : Ptr) :=
  out.logs ++ ReleaseEnd.logs z change o m p seq rev n left right

structure Receipt (s u : SvmState) (b : Slots) (ctx n left right : Ptr) (z : Plan)
    (mode : Mode) (o m p l : Raw) (keys : RiskWire.Keys) (x : Row) (change : Venue.Tick.Change)
    (out : Cross.Stage) (seq rev : Ptr) (ledger : Raw) : Prop where
  accepted : ReleaseFlowTail.allowed z m p l keys x change out seq rev ledger
  pages : pageImages mode u z out
  poolData : poolChange s u b z mode keys x out
  others : ∀ k : Key, k ≠ keys.settlement → k ∉ names mode →
    RiskWire.lookup out.remaining k = RiskWire.lookup z.xs k
  record : BytesAt u (AccountView.dataPtr b.record) (ReleaseRevision.record z.record change.location seq).data
  margin : BytesAt u (AccountView.dataPtr b.margin) (ReleasePayStore.parent m right rev).data
  pos : BytesAt u (AccountView.dataPtr b.pos) (position p x left).data
  cash : BytesAt u (AccountView.dataPtr b.ledger) ledger.data
  trace : traceOf u = traceOf (OwnerTriple.logged s (events z change out o m p seq rev n left right))
  frame : ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → mode.outside j → protects s b z keys x j → u.mem j = s.mem j

theorem append (es : List Bytes) (same : traceOf t = traceOf s) :
    traceOf (OwnerTriple.logged t es) = traceOf (OwnerTriple.logged s es) := by
  simp only [traceOf,Prod.mk.injEq] at same
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
  grind

theorem result (h : Input s b ctx z mode o m p l keys x)
    (op : tail b ctx n left right s = .ok () u) :
    ∃ change out seq rev ledger, Receipt s u b ctx n left right z mode o m p l keys x change out seq rev ledger := by
  obtain ⟨c,w,i,j,d,post⟩ := ReleaseFlowTail.receipt h op
  obtain ⟨t,row,last⟩ := post.progress
  refine ⟨c,w,i,j,d,post.accepted,?_,poolImage h post,unrelated h post,last.record,last.margin,
    ?_,last.cash,?_,fixed h post⟩
  · cases mode with
    | inactive => trivial
    | indexed a dest cap =>
      obtain ⟨r,q,fromKey,toKey,_,first,second,account⟩ := last.pages
      exact ⟨r,q,(unchanged row _ (Ne.symm h.distinct.1)).trans fromKey,
        (unchanged row _ (Ne.symm h.distinct.2)).trans toKey,first,second,account⟩
  · rw [position,← ReleaseSlot.host h.cash.ps]
    exact last.position
  · refine last.trace.trans ((append _ row.trace).trans ?_)
    simp [events,ReleaseEnd.logs,OwnerTriple.logged,ReleaseFinish.event,OwnerPay.event,settledPosition]

end Program.ReleaseFlowResult
