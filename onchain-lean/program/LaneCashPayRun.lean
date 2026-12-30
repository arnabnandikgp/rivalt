import LaneCashAfter

namespace Program.LaneCashPayRun
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBank (Bank)
open LaneCashPlan (out pay snapshot)
open LaneCashWire (Accounts money policy Request terms)
open LaneCashAttach (Before)
open LaneCashWindow (Window)
open LaneCashInvoice (Provider)
open LaneCashEvents (revision changed)
open CollectPoolLocator (Layout)
open CollectSequence (bind refused)
open Portfolio (Row due valid)
open Governance (Env)
open LaneCashAfter (After)
open LaneCashMove (release)
variable {s t u : SvmState} {ctx m ip r keyPtr seq : Ptr} {D : Layout} {ac : Accounts} {x : Row}
    {y : LaneCashMove.Funds} {rows : List Raw} {used older : List Key}
    {pair : Option LaneCashPlan.AccountsPaid} {e : Env} {plan : LaneCashPlan.Plan} {req : Request}

def Refusal (s : SvmState) (op : SolanaM Unit) :=
  ∃ code t, op s = .err code t ∧ traceOf t = traceOf s

def Disposition (D : Layout) (s : SvmState) (ctx m ip : Ptr) (ac : Accounts)
    (rows : List Raw) (plan : LaneCashPlan.Plan) (older : List Key) (op : SolanaM Unit) :=
  (∃ t, op s = .ok () t ∧ After D s t ctx m ip ac rows plan older ∧
    (changed ac plan = true → revision ac < 2^64)) ∨
  (¬revision ac < 2^64 ∧ changed ac plan = true ∧ Refusal s op)

variable (h : Before D s ctx m ip r keyPtr ac x y used)
    (bank : Bank D s ctx rows (used ++ older)) (window : Window D rows)
    (svc : 0 < (due x).toNat → Provider s ctx ip rows (used ++ older) e ac)
    (dir : req.into = false) (snap : snapshot e ac rows = some (x,used))
    (ok : release (money ac) req.amount x (policy ac) = some y)

theorem agreed (dir : req.into = false) (snap : snapshot e ac rows = some (x,used))
    (ok : release (money ac) req.amount x (policy ac) = some y)
    (paid : pay e ac rows (due x).toNat = some pair) :
    LaneCashPlan.plan e ac rows req = some (out ac x y pair used) :=
  LaneCashSelection.decision.mpr (Or.inr ⟨dir,x,used,y,pair,snap,ok,paid,rfl⟩)

theorem denied (dir : req.into = false) (snap : snapshot e ac rows = some (x,used))
    (bad : release (money ac) req.amount x (policy ac) = none ∨ pay e ac rows (due x).toNat = none) :
    LaneCashPlan.plan e ac rows req = none := by
  cases step : LaneCashPlan.plan e ac rows req with
  | none => rfl
  | some plan =>
    rcases LaneCashSelection.decision.mp step with ⟨into,_⟩|⟨_,x',keys,y',pair',sel,rel,paid,_⟩
    · simp [dir] at into
    rw [snap] at sel
    cases sel
    rcases bad with no|no
    · rw [no] at rel;contradiction
    · rw [no] at paid;contradiction

include h bank window svc dir snap ok

theorem decision :
    (∃ pair, LaneCashPlan.plan e ac rows req = some (out ac x y pair used) ∧
      Disposition D s ctx m ip ac rows (out ac x y pair used) older
        (LaneCashDebit.pay ctx m ip r)) ∨
    (LaneCashPlan.plan e ac rows req = none ∧ Refusal s (LaneCashDebit.pay ctx m ip r)) := by
  rcases LaneCashInvoice.decision bank h.bill svc y with
      ⟨pair,t,seq,paid,op,receipt⟩|⟨no,code,t,err,quiet⟩
  · have plan := agreed dir snap ok paid
    have terms := LaneCashClaimTerms.fromPlan h.shape plan
    have valid := (LaneCashMove.outgoing.mp ok).2.2.2.1
    have input := LaneCashAttach.build h valid terms receipt
    have member := LaneCashAfter.members bank svc paid y
    have finish (u : SvmState) := LaneCashAfter.result h bank window member receipt (u:=u)
    have eq : LaneCashDebit.pay ctx m ip r s = LaneCashCopy.finish ctx m ip r seq t :=
      bind op _
    refine Or.inl ⟨pair,plan,?_⟩
    by_cases enough : revision ac < 2^64
    · obtain ⟨u,last,output⟩ := LaneCashCopy.accepted input enough
      exact Or.inl ⟨u,eq.trans last,finish u output,fun _ => enough⟩
    rcases LaneCashCopy.exhausted input enough with ⟨yes,fail⟩|⟨no,u,last,output⟩
    · exact Or.inr ⟨enough,yes,6010,t,eq.trans fail,receipt.quiet⟩
    · exact Or.inl ⟨u,eq.trans last,finish u output,by simp [no]⟩
  · exact Or.inr ⟨denied dir snap (.inr no),code,t,refused err _,quiet⟩

end Program.LaneCashPayRun
