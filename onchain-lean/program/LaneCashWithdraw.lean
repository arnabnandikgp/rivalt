import LaneCashApplied

namespace Program.LaneCashWithdraw
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBank (Bank)
open LaneCashPlan (snapshot)
open LaneCashWire (Accounts money policy Request terms)
open LaneCashAttach (Before)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashInvoice (Provider)
open LaneCashEvents (revision changed)
open CollectPoolLocator (Layout)
open CollectSequence (bind refused)
open Portfolio (Row due)
open Governance (Env)
open LaneCashPayRun (Refusal)
open LaneCashDebit (debit)
open LaneCashApplied (Applied)
variable {s t u v : SvmState} {ctx m ip r keyPtr l b n risk : Ptr} {D : Layout} {ac : Accounts}
    {x : Row} {y : LaneCashMove.Funds} {rows : List Raw} {used older : List Key}
    {pair : Option LaneCashPlan.AccountsPaid} {e : Env} {plan : LaneCashPlan.Plan} {req : Request}
    {initial : SvmState}

/-- Only address services for a positively charged row are requested.
The caller supplies these after the checked provisional debit. -/
def Addresses (D : Layout) (initial s : SvmState) (ctx m ip l b r keyPtr n : Ptr) (ac : Accounts) (rows : List Raw)
    (x : Row) (used older : List Key) (e : Env) :=
  ∀ t u (y : LaneCashMove.Funds),
    LaneCashFree.check ctx m ip l b n initial = .ok (UInt64.ofNat y.cash,UInt64.ofNat y.free) t →
    debit ctx m ip (UInt64.ofNat y.cash) (UInt64.ofNat y.free) t = .ok () u →
    LaneCashReleased.Output s t ctx x (money ac) →
    LaneCashDebit.Effect t u m ip ac (LaneCashPlan.out ac x y none used) →
    Before D u ctx m ip r keyPtr ac x y used →
    Bank D u ctx rows (used ++ older) → 0 < (due x).toNat →
    Provider u ctx ip rows (used ++ older) e ac

def Verdict (D : Layout) (s initial : SvmState) (ctx m ip : Ptr) (ac : Accounts)
    (rows : List Raw) (older : List Key) (e : Env) (req : Request) (op : SolanaM Unit) :=
  (∃ plan t, LaneCashPlan.plan e ac rows req = some plan ∧ op initial = .ok () t ∧
    Applied D s t ctx m ip ac rows plan older ∧ (changed ac plan = true → revision ac < 2^64)) ∨
  ((LaneCashPlan.plan e ac rows req = none ∨ ¬revision ac < 2^64) ∧ Refusal initial op)

theorem decision (op : Collect.snapshot ctx (ip+53) initial = .ok risk s)
    (quiet : traceOf s = traceOf initial)
    (terms : LaneCashExit.Terms s ctx ip l b risk x (policy ac) (money ac))
    (original : Original D s ctx m ip r keyPtr ac) (bank : Bank D s ctx rows (used ++ older))
    (window : Window D rows)
    (svc : Addresses D initial s ctx m ip l b r keyPtr n ac rows x used older e)
    (dir : req.into = false) (amount : req.amount = n.toNat)
    (snap : snapshot e ac rows = some (x,used)) :
    Verdict D s initial ctx m ip ac rows older e req (LaneCash.withdraw ctx m ip l b r n) := by
  have low := original.bounds.low
  have start := original.bounds.start
  have fit := original.margin.fits
  have size := original.shape.margin
  have free : (s.readU64 (m+83)).toNat = (money ac).free :=
    read64 original.margin 83 (by omega)
  rw [LaneCashDebit.parts]
  rcases LaneCashFree.decision op terms (by omega) (by omega) free n with
    ⟨y,t,ok,outcome,checked⟩|⟨no,t,code,trace,fail,_⟩
  · obtain ⟨u,debitOp,write,before⟩ := LaneCashApplied.prepared original outcome snap ok
    have current := LaneCashCarry.afterDebit original outcome write bank window
    have eq : (do
        let v ← LaneCashFree.check ctx m ip l b n
        debit ctx m ip v.1 v.2
        LaneCashDebit.pay ctx m ip r : SolanaM Unit) initial = LaneCashDebit.pay ctx m ip r u := by
      rw [bind checked,bind debitOp]
    have silent := write.accounts.quiet.trans (outcome.quiet.trans quiet)
    rw [← amount] at ok
    rcases LaneCashPayRun.decision before current window
        (svc t u y checked debitOp outcome write before current) dir snap ok with
      ⟨pair,plan,⟨v,last,after,room⟩|⟨over,_,code,v,last,trace⟩⟩|⟨no,code,v,last,trace⟩
    · exact Or.inl ⟨_,v,plan,eq.trans last,LaneCashApplied.join original outcome write after,room⟩
    · exact Or.inr ⟨Or.inr over,code,v,eq.trans last,trace.trans silent⟩
    · exact Or.inr ⟨Or.inl no,code,v,eq.trans last,trace.trans silent⟩
  · rw [← amount] at no
    exact Or.inr ⟨Or.inl (LaneCashPayRun.denied dir snap (.inl no)),code,t,refused fail _,
      trace.trans quiet⟩

variable {op : SolanaM Unit}

theorem accepted (verdict : Verdict D s initial ctx m ip ac rows older e req op)
    (ok : op initial = .ok () t) :
    ∃ plan, LaneCashPlan.plan e ac rows req = some plan ∧
      Applied D s t ctx m ip ac rows plan older ∧
      (changed ac plan = true → revision ac < 2^64) := by
  rcases verdict with ⟨p,u,model,run,result,room⟩|⟨_,code,u,run,_⟩
  · rw [ok] at run
    cases run
    exact ⟨p,model,result,room⟩
  · rw [ok] at run;contradiction

theorem sufficient (verdict : Verdict D s initial ctx m ip ac rows older e req op)
    (planOK : LaneCashPlan.plan e ac rows req = some plan) (room : revision ac < 2^64) :
    ∃ t, op initial = .ok () t ∧ Applied D s t ctx m ip ac rows plan older := by
  rcases verdict with ⟨p,t,model,run,result,_⟩|⟨no|over,_⟩
  · rw [planOK] at model
    cases model
    exact ⟨t,run,result⟩
  · rw [no] at planOK;contradiction
  · exact False.elim (over room)

theorem silent (verdict : Verdict D s initial ctx m ip ac rows older e req op)
    (no : LaneCashPlan.plan e ac rows req = none) : Refusal initial op := by
  rcases verdict with ⟨p,t,model,_⟩|⟨_,refusal⟩
  · rw [no] at model;contradiction
  · exact refusal

end Program.LaneCashWithdraw
