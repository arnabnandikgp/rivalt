import LaneCashMigrationTrace

namespace Program.LaneCashLiveFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashHost (placement)
open CollectSequence (refused)
open CollectPoolLocator (Layout)
open TickPath (Site)
open LaneCashPageJournal (start stop)
open LaneCashEvents (membership)
open LaneCashMask (finish)
open LaneCashLanding (Landed)
open LaneCashIdleEvent (increment sequence revised)
open LaneCashOutcome (record)
variable {s t u v : SvmState} {ctx r layout : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old : Raw} {k dest : Key} {D : Layout} {plan : Plan} {c d : Venue.Tick.Cell}
    {out : Venue.Tick.Change} {cap : Ptr}

structure Done (s t : SvmState) (ctx r cap : Ptr) (a : Accounts) (rows : List Raw)
    (plan : Plan) (src dst : Site) (out : Venue.Tick.Change) : Prop where
  updated : BytesAt t r (record a out.location).data
  trace : traceOf t = traceOf (OwnerTriple.logged s [membership a plan out.location])
  receipt : ∃ c d, ReleaseIndexed.Post s t ctx r a.domain a.layout a.execution
    (journal plan rows) src dst (sequence a) cap out c d

theorem decision (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (h : ReleaseLive.Input t ctx layout r cap e a.domain a.layout a.execution
      (journal plan rows) (start D a old) (stop D a plan raw)) :
    (∃ out v, placement e a rows plan = some out ∧ finish ctx layout r t = .ok () v ∧
      Done t v ctx r cap a rows plan (start D a old) (stop D a plan raw) out) ∨
    (placement e a rows plan = none ∧ Refusal t (finish ctx layout r)) := by
  have step : finish ctx layout r = ReleaseIndexed.run ctx layout r := rfl
  rw [step]
  have inc := increment land.revisionOk
  cases result : placement e a rows plan with
  | some change =>
    have move := (land.model change).mp result
    obtain ⟨v,run⟩ := (ReleaseIndexed.decision h).mpr ⟨⟨_,move⟩,_,inc⟩
    obtain ⟨out,seq,c,d,actual,next,post⟩ := ReleaseIndexed.receipt h run
    rw [inc] at next
    cases next
    have paid := post.record
    rw [revised land.revisionOk] at paid
    have id := result.symm.trans ((land.model out).mpr actual)
    exact Or.inl ⟨out,v,id,run,paid,post.trace,c,d,post⟩
  | none =>
    refine Or.inr ⟨rfl,?_⟩
    cases op : Tick.migrate ctx layout r t with
    | ok y u =>
      cases y
      obtain ⟨out,move⟩ := (TickReceipt.decision h.migrate).mp ⟨u,op⟩
      have yes := (land.model out).mpr move
      rw [result] at yes;contradiction
    | err code u =>
      have tr := LaneCashMigrationTrace.quiet h.migrate.program r
      rw [op] at tr
      exact ⟨code,u,refused op _,tr⟩

end Program.LaneCashLiveFinish
