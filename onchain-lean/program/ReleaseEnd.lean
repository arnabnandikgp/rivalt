import ReleaseCarry

namespace Program.ReleaseEnd
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage OwnerEvents ReleaseRoute
open ReleaseBranch

/-! After applying the settled row and checking the used-account mask,
the remaining decisions are migration and the three revisions. -/
def run (b : Slots) (ctx n left right : Ptr) : SolanaM Unit := do
  ReleaseBranch.run b ctx
  ReleaseFinish.run b.margin b.pos ctx (AccountView.dataPtr b.ledger) n left right

def collect (b : Slots) (ctx : Ptr) : SolanaM Unit := do
  Collect.applyRow ctx (AccountView.dataPtr b.pos+53) (ctx+160) (AccountView.dataPtr b.ledger)
  Collect.finish ctx

def allowed (z : Plan) (m l : Raw) (amount : Nat) :=
  (∃ out, z.migration = some out) ∧
  (∃ seq, Transfer.next (word z.record 108) = some seq) ∧
  (∃ rev, Transfer.next (word m 101) = some rev) ∧
  ∃ ledger, Venue.Release.credit l amount = some ledger

def logs (z : Plan) (out : Venue.Tick.Change) (o m p : Raw) (seq rev n left right : Ptr) :=
  [z.event seq out,ReleaseFinish.event o m p (UInt64.ofNat z.e.clock.slot) n left right rev]

structure Post (s u : SvmState) (b : Slots) (ctx n left right : Ptr) (z : Plan) (mode : Mode)
    (o m p l : Raw) (amount : Nat) (out : Venue.Tick.Change) (seq rev : Ptr) (ledger : Raw) : Prop where
  migration : z.migration = some out
  recordSeq : Transfer.next (word z.record 108) = some seq
  parentSeq : Transfer.next (word m 101) = some rev
  credit : Venue.Release.credit l amount = some ledger
  pages : mode.pages u z out
  record : BytesAt u (AccountView.dataPtr b.record) (ReleaseRevision.record z.record out.location seq).data
  margin : BytesAt u (AccountView.dataPtr b.margin) (ReleasePayStore.parent m right rev).data
  position : BytesAt u (AccountView.dataPtr b.pos) (ReleasePayStore.position p left).data
  cash : BytesAt u (AccountView.dataPtr b.ledger) ledger.data
  trace : traceOf u = traceOf (OwnerTriple.logged s (logs z out o m p seq rev n left right))
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → mode.outside j →
    ¬ inSpanNat (ctx+328+19) 8 j → ¬ inSpanNat (AccountView.dataPtr b.record) 124 j →
    ¬ inSpanNat (AccountView.dataPtr b.margin) 1698 j → ¬ inSpanNat (AccountView.dataPtr b.pos) 157 j →
    ¬ inSpanNat (AccountView.dataPtr b.ledger) 76 j → u.mem j = s.mem j

variable {s t u : SvmState} {b : Slots} {ctx n left right : Ptr} {z : Plan} {mode : Mode}
    {o m p l : Raw} {amount : Nat} (h : ReleaseCarry.Input s b ctx z mode o m p l amount)

theorem optional (cond : Bool) (a b : SolanaM Unit) :
    ((if cond then a else pure ()) >>= fun _ => b) =
      (if cond then (a >>= fun _ => b) else b) := by
  cases cond <;> rfl

theorem parts (b : Slots) (ctx n left right : Ptr) :
    tail b ctx n left right = (collect b ctx >>= fun _ => run b ctx n left right) := by
  simp only [tail,collect,run,ReleaseBranch.run,ReleaseIndexed.run,ReleaseRecordEvent.run,
    ReleaseFinish.run,ReleasePayStore.pay,ReleaseLedger.run,GovernRole.assoc,optional]

include h in
theorem receipt (op : run b ctx n left right s = .ok () u) :
    ∃ out seq rev ledger, Post s u b ctx n left right z mode o m p l amount out seq rev ledger := by
  obtain ⟨⟨⟩,t,first,second⟩ := (bind_ok_iff ..).mp op
  obtain ⟨out,seq,mig,inc,event⟩ := ReleaseBranch.receipt h.branch first
  obtain ⟨rev,ledger,next,funds,last⟩ := ReleaseFinish.receipt (ReleaseCarry.money h event) second
  obtain ⟨image,pages⟩ := ReleaseCarry.outputs h event last mig
  refine ⟨out,seq,rev,ledger,mig,inc,next,funds,pages,image,last.margin,last.pos,last.ledger,last.trace.trans
    ((OwnerEmit.loggedTrace _ event.trace).trans ?_),?_⟩
  · simp [OwnerTriple.logged,logs]
  · intro j ge page gen rec ma ip cash
    have level := event.level
    exact (last.frame j (by omega) ma ip cash).trans (event.keep j ge page gen rec)

include h in
theorem decision (n left right : Ptr) :
    (∃ u, run b ctx n left right s = .ok () u) ↔ allowed z m l amount := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨out,seq,rev,ledger,ok⟩ := receipt h op
    exact ⟨⟨out,ok.migration⟩,⟨seq,ok.recordSeq⟩,⟨rev,ok.parentSeq⟩,⟨ledger,ok.credit⟩⟩
  · rintro ⟨mig,record,⟨rev,next⟩,⟨ledger,credit⟩⟩
    obtain ⟨t,first⟩ := (ReleaseBranch.decision h.branch).mpr ⟨mig,record⟩
    obtain ⟨_,_,_,_,event⟩ := ReleaseBranch.receipt h.branch first
    have done := ReleaseFinish.finish (ReleaseCarry.money h event) left right n
    rw [next,credit] at done
    obtain ⟨u,op,_⟩ := done
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,first,op⟩⟩

end Program.ReleaseEnd
