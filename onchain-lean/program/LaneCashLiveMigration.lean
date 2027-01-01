import LaneCashLiveService

namespace Program.LaneCashLiveMigration
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashHost (placement)
open CollectSequence (bind refused)
open CollectPoolLocator (Layout)
open LaneCashPageJournal (start stop)
open LaneCashEvents (revision)
open TickAfter (page)
open LaneCashMask (check finish)
open LaneCashLanding (Landed)
open LaneCashLiveMembers (current)
open LaneCashLiveFinish (Done)
open LaneCashLiveInput (Input)
variable {s t u v z : SvmState} {ctx ip r layout m : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old : Raw} {k dest : Key} {D : Layout} {plan : Plan} {req : Request}
    {out : Venue.Tick.Change} {env : FirmRule.Env} {keyPtr : Ptr}

def Complete (D : Layout) (t y : SvmState) (ctx r layout : Ptr) (e : Env)
    (a : Accounts) (rows : List Raw) (plan : Plan) (k : Key) (out : Venue.Tick.Change) :=
  ∃ u v old raw dest, TickMemberFrame.Frame t u (ctx+328) 96 ∧
    Landed D u v ctx r (u.readU64 (layout+56)) e a rows plan k dest old raw ∧
    Done v y ctx r (u.readU64 (layout+56)) a rows plan (start D a old) (stop D a plan raw) out

def Verdict (D : Layout) (t : SvmState) (ctx layout r ip : Ptr) (a : Accounts) (plan : Plan)
    (e : Env) (rows : List Raw) (k : Key) :=
  let op := LaneCash.migrate ctx layout r ip 0
  (revision a < 2^64 ∧ ∃ out y, placement e a rows plan = some out ∧ op t = .ok () y ∧
    Complete D t y ctx r layout e a rows plan k out) ∨
  ((¬revision a < 2^64 ∨ placement e a rows plan = none) ∧ Refusal t op)

theorem afterPage (step : Tick.after ctx r ip layout (t.readU64 (ip+45)) t =
    page ctx r true u) :
    LaneCash.migrate ctx layout r ip 0 t =
      (LaneCashLanding.run ctx r 0 >>= fun _ => finish ctx layout r) u := by
  rw [LaneCashMask.parts,LaneCashLanding.run,GovernRole.assoc]
  cases branch : page ctx r true u with
  | ok val v =>
    cases val
    rw [bind (step.trans branch),bind branch]
  | err code v => rw [refused (step.trans branch),refused branch]

variable (h : Input D z s t ctx m ip r keyPtr layout a rows plan req e env k)
include h

theorem decision : Verdict D t ctx layout r ip a plan e rows k := by
  have beginAt := LaneCashLiveInput.start h
  rcases LaneCashDestination.produced beginAt rfl r with
    ⟨go,fit,u,made,im,step⟩|⟨bad,code,u,fail,tr⟩
  · obtain ⟨fr,next,signed,tagEq⟩ := current beginAt h.live.valid h.ok h.active im fit
    rw [tagEq] at step
    have route := afterPage step
    obtain ⟨old,dest,svc⟩ := LaneCashLiveService.prepare h go made fr next signed
    rcases LaneCashLanding.decision svc h.ok with
      ⟨raw,v,check,land⟩|⟨bad,code,v,err,tr⟩
    · have prog := LaneCashLiveService.release h fr next svc.name land
      rw [bind check] at route
      rcases LaneCashLiveFinish.decision land prog with
        ⟨out,y,put,op,done⟩|⟨bad,code,y,err,tr⟩
      · exact Or.inl ⟨land.revisionOk,out,y,put,route.trans op,u,v,old,raw,dest,fr,land,done⟩
      · exact Or.inr ⟨Or.inr bad,code,y,route.trans err,tr.trans (land.frame.trace.trans fr.quiet)⟩
    · exact Or.inr ⟨bad,code,v,route.trans (refused err _),tr.trans fr.quiet⟩
  · refine Or.inr ⟨Or.inr (LaneCashPlacement.excluded h.ok bad),code,u,?_,tr⟩
    rw [LaneCashMask.parts,refused fail]

end Program.LaneCashLiveMigration
