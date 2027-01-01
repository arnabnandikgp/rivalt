import LaneCashEndService

namespace Program.LaneCashFinalState
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request money)
open LaneCashPlan (Plan)
open Governance (Env)
open LaneCashHost (early)
open CollectSequence (bind refused)
open CollectPoolLocator (Layout Sized Data)
open LaneCashSettled (free)
open LaneCashOutcome (position margin record)
open LaneCashEvents (first last)
open OwnerTriple (logged)
open LaneCashRevisions (Advanced book)
open AccountView (dataPtr)
open LaneCashMigrated (clear)
open LaneCashEndInput (Input bookAt)
open LaneCashEndFrame (level images)
variable {s t u z : SvmState} {ctx r b j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change} {oldFrac : Ptr}
    {amount : Ptr} {ma pos lane : Ptr}

structure Committed (D : Layout) (z u : SvmState) (ctx ma pos lane r : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (out : Venue.Tick.Change) : Prop where
  marginData : BytesAt u (dataPtr ma) (margin a plan).data
  positionData : BytesAt u (dataPtr pos) (position a plan).data
  recordData : BytesAt u r (record a out.location).data
  laneData : BytesAt u (dataPtr lane) (book a).data
  names : out.pages.map (·.account.key) = rows.map (·.account.key)
  pages : ∀ k ∈ out.used, D.size k = 4393
  sizes : Sized D out.pages
  data : Data D u out.pages
  keep : ∀ j : Ptr, z.stackSp.toNat ≤ j.toNat →
    free D ctx (dataPtr ma) (dataPtr pos) r plan out j →
    ¬ inSpanNat (dataPtr lane) 191 j → u.mem j = z.mem j

theorem commit (h : Input D z s ctx ma pos lane b r a rows e req plan out)
    (adv : Advanced s t (dataPtr lane) (dataPtr ma) a plan)
    (frame : OwnerScratch.Below t u u.stackSp) :
    Committed D z u ctx ma pos lane r a rows plan out := by
  obtain ⟨_,done⟩ := h.paid.effects
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  have bound := h.orig.bounds.endAt
  have low := h.orig.below
  have hi := h.orig.bounds.low
  have depth := (level h adv).2.1
  obtain ⟨positionAt,recordAt⟩ := images h adv
  refine ⟨FundEvent.move adv.marginData.image (fun j ge _ => frame.keep j (by omega)),
    FundEvent.move positionAt.image (fun j ge _ => frame.keep j (by omega)),
    FundEvent.move recordAt.image (fun j ge _ => frame.keep j (by omega)),
    FundEvent.move adv.lane.image (fun j ge _ => frame.keep j (by omega)),
    done.names,done.pages,done.sizes,?_,?_⟩
  · intro x mem
    apply FundEvent.move (done.data x mem)
    intro j ge lt
    have size := done.sizes x mem
    have high := D.low x.account.key (by omega)
    exact (frame.keep j (by omega)).trans
      (adv.keep j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  · intro j ge clear away
    have ma := clear.2.1
    exact (frame.keep j (by omega)).trans
      ((adv.keep j away (by unfold inSpanNat;omega)).trans (h.paid.keep j ge clear))

def run (ctx ma pos lane b r oldFrac amount : Ptr) (dir : Bool) : SolanaM Unit := do
  LaneCashRevisions.run (dataPtr lane) (dataPtr ma)
  LaneCashFinalLogs.run ctx ma pos lane b r oldFrac amount dir

theorem decision (h : Input D z s ctx ma pos lane b r a rows e req plan out)
    (prior : oldFrac.toNat = (money a).fraction) (value : req.amount = amount.toNat) :
    let op := run ctx ma pos lane b r oldFrac amount req.into
    (LaneCashHost.room a = true ∧ ∃ u, op s = .ok () u ∧
      Committed D z u ctx ma pos lane r a rows plan out ∧
      traceOf u = traceOf (logged z (early a plan out.location ++ last a plan req z.slot.toNat))) ∨
    (LaneCashHost.room a = false ∧ ∃ code u, op s = .err code u ∧
      traceOf u = traceOf (logged z (early a plan out.location))) := by
  dsimp only
  obtain ⟨_,done⟩ := h.paid.effects
  have apart := Nat.le_trans h.extra.order.first (Nat.le_trans
    (Nat.le_add_right _ 32) h.extra.order.key)
  rcases LaneCashRevisions.decision h.orig.shape (bookAt h) done.margin apart with
    ⟨room,t,op,adv⟩|⟨full,code,u,op,tr⟩
  · obtain ⟨u,ev,trace,frame⟩ := LaneCashEndService.events h adv room prior value
    exact Or.inl ⟨room,u,by rw [run,bind op,ev],commit h adv frame,trace⟩
  · exact Or.inr ⟨full,code,u,refused op _,tr.trans h.paid.trace⟩

end Program.LaneCashFinalState
