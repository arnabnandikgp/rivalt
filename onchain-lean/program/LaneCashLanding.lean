import LaneCashNewFrame

namespace Program.LaneCashLanding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan destination journal witnesses)
open LaneCashPrior (origin)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashDestination (licensed)
open LaneCashHost (placement)
open LaneCashIdle (inactive)
open LaneCashPageRule (Envelope)
open CollectSequence (bind refused)
open CollectPoolLocator (Layout Sized)
open TickPath (Pages)
open LaneCashPageJournal (start stop)
open LaneCashDestinationRule (Present)
open TickAgreement (Context)
open LaneCashLiveDirectory (Source Assigned Apart)
open LaneCashPageTrace (Range)
open LaneCashLiveMask (visited)
open LaneCashBank (Bank)
open LaneCashEvents (revision)
open LaneCashNewVisit (Visit Hit)
open TickAfter (page)
open LaneCashMask (check)
open LaneCashNewFrame (Effect marked)
variable {s t u : SvmState} {ctx r acc : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old : Raw} {k dest : Key} {D : Layout} {plan : Plan} {req : Request} {c : Venue.Tick.Cell}
    {out : Venue.Tick.Change} {cap : Ptr} {used : List Key}

def run (ctx r extra : Ptr) : SolanaM Unit := do
  page ctx r true
  check ctx extra

structure Input (D : Layout) (s : SvmState) (ctx r cap : Ptr) (e : Env) (a : Accounts)
    (rows : List Raw) (plan : Plan) (k dest : Key) (old : Raw) : Prop where
  bank : Bank D s ctx (journal plan rows) (witnesses plan ++ [k])
  visit : Visit s ctx r e a plan rows k dest
  window : Range s (journal plan rows) dest
  size : Sized D rows
  prior : Source D e a rows plan old
  name : old.account.key = k
  active : ¬inactive a
  ready : licensed a = true
  directory : ∀ raw, TickRule.Indexed a.layout a.execution
    (start D a old) (stop D a plan raw) cap
  assigned : Assigned e a rows
  envelope : Envelope e a rows
  apart : Apart D

structure Landed (D : Layout) (s t : SvmState) (ctx r cap : Ptr) (e : Env) (a : Accounts)
    (rows : List Raw) (plan : Plan) (k dest : Key) (old raw : Raw) : Prop where
  revisionOk : revision a < 2^64
  bank : Bank D t ctx (journal plan rows) (visited plan k dest)
  frame : Effect s t ctx
  recData : TickRecord.Record t ctx r a.execution
  ptr : t.readU64 (ctx+424) = D.ptr dest
  space : 17179869184 ≤ (D.ptr dest).toNat ∧ (D.ptr dest).toNat+4393 < 2^64
  name : raw.account.key = dest
  context : Context e a.layout a.execution (journal plan rows)
    (start D a old) (stop D a plan raw) cap
  pages : Pages (start D a old) (stop D a plan raw)
  model : ∀ out, placement e a rows plan = some out ↔
    Venue.Tick.migrate e a.layout a.execution (journal plan rows)
      (origin a) (destination plan) false = some out

variable (h : Input D s ctx r cap e a rows plan k dest old)
include h

theorem missing (no : ¬Present e a plan rows dest) : placement e a rows plan = none := by
  cases op : placement e a rows plan
  · rfl
  · exact False.elim (no (LaneCashDestinationRule.required h.prior.1 h.prior.2.1
      (h.directory old) h.visit.signed (LaneCashNewVisit.key h.visit) h.active op))

theorem reached (ok : LaneCashPlan.plan e a rows req = some plan)
    (hit : Hit s t ctx r e a plan rows k dest raw acc) :
    (run ctx r 0 s = .ok () (marked t ctx acc) ∧
      Landed D s (marked t ctx acc) ctx r cap e a rows plan k dest old raw) ∨
    ((¬revision a < 2^64 ∨ placement e a rows plan = none) ∧ Refusal s (run ctx r 0)) := by
  have hi : ctx.toNat+432 ≤ 0x400000000 := by have := h.bank.low;omega
  have bank := LaneCashNewFrame.bankAfter hit h.bank
  have eff := (LaneCashNewFrame.change hit hi).1
  have step := LaneCashNewFrame.test h.visit hit hi
  by_cases rev : revision a < 2^64
  · rw [ite_eq_left rev] at step
    obtain ⟨ptr,win,next⟩ := LaneCashNewFrame.link h.visit hit h.bank h.window
    obtain ⟨context,pages⟩ := LaneCashLiveDirectory.agreed ok h.size h.bank.sz h.prior next
      (h.directory raw) h.assigned h.envelope h.apart
    have rule (out : Venue.Tick.Change) := LaneCashLiveMask.spec (out:=out) h.ready h.active context pages
    simp only [h.name,hit.name] at rule
    have mask := LaneCashMask.complete bank.view 0
    cases used : Cross.accountSet rows (visited plan k dest)
    · rw [used] at mask
      have no : placement e a rows plan = none := by
        cases yes : placement e a rows plan
        · rfl
        · exact False.elim (Bool.false_ne_true (used.symm.trans (((rule _).mp yes).2)))
      exact Or.inr ⟨Or.inr no,6028,_,by rw [run,bind step];exact mask,eff.trace⟩
    · rw [used] at mask
      refine Or.inl ⟨by rw [run,bind step];exact mask,rev,bank,eff,LaneCashNewFrame.inputs h.visit hi eff,
        (SvmState.readU64_writeU64_same ..).trans ptr,win,hit.name,context,pages,?_⟩
      intro out
      rw [rule out,used,and_iff_left rfl]
  · rw [ite_eq_right rev] at step
    exact Or.inr ⟨Or.inl rev,6010,_,refused step _,eff.trace⟩

theorem decision (ok : LaneCashPlan.plan e a rows req = some plan) :
    (∃ raw u, run ctx r 0 s = .ok () u ∧
      Landed D s u ctx r cap e a rows plan k dest old raw) ∨
    ((¬revision a < 2^64 ∨ placement e a rows plan = none) ∧ Refusal s (run ctx r 0)) := by
  rcases LaneCashNewVisit.decision h.visit h.window with ⟨raw,acc,t,hit⟩|⟨bad,c,u,err,tr⟩
  · rcases reached h ok hit with yes|no
    · exact Or.inl ⟨raw,_,yes⟩
    · exact Or.inr no
  · refine Or.inr ⟨Or.inr (missing h bad),c,u,?_,tr⟩
    rw [run,page,ite_eq_left rfl,refused (refused err _)]

end Program.LaneCashLanding
