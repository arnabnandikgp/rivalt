import LaneCashReady

namespace Program.LaneCashDirection
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money Request)
open LaneCashPlan (Plan topUp)
open LaneCashHealth (funded)
open LaneCashDeposit (credit)
open LaneCashProvision (Original)
open LaneCashPayRun (Refusal)
open LaneCashBank (Bank)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open CollectSequence (bind refused)
open Governance (Env)
open LaneCashEvents (changed revision)
open LaneCashReady (Ready)
open LaneCashServices (Calls)
open LaneCashTerms (Reads)
open LaneCashPointers (Pointers)
open LaneCashSite (Site)
open LaneCashSnapshot (Canonical)
variable {s t u : SvmState} {ctx m ip r l b n keyPtr layout extra : Ptr} {a : Accounts}
    {rows : List Raw} {older : List Key} {req : Request} {D : Layout} {e : Env} {plan : Plan}

def takeStep (ctx m ip l b r n : Ptr) (dir : Bool) : SolanaM Unit :=
  if dir then LaneCashIncoming.run ctx m ip n else LaneCash.withdraw ctx m ip l b r n

def through (ctx m ip l b r n layout extra : Ptr) (dir : Bool) : SolanaM Unit := do
  takeStep ctx m ip l b r n dir
  LaneCash.migrate ctx layout r ip extra

def Result (D : Layout) (s : SvmState) (ctx m ip l b r n layout extra : Ptr) (a : Accounts)
    (rows : List Raw) (older : List Key) (e : Env) (req : Request) :=
  (∃ plan t, LaneCashPlan.plan e a rows req = some plan ∧
    takeStep ctx m ip l b r n req.into s = .ok () t ∧
    (changed a plan = true → revision a < 2^64) ∧
    Ready D s t ctx m ip a rows plan older req.into) ∨
  ((LaneCashPlan.plan e a rows req = none ∨ ¬revision a < 2^64) ∧
    Refusal s (through ctx m ip l b r n layout extra req.into))

theorem early (bad : Refusal s (takeStep ctx m ip l b r n req.into)) (layout extra : Ptr) :
    Refusal s (through ctx m ip l b r n layout extra req.into) := by
  obtain ⟨code,t,fail,quiet⟩ := bad
  exact ⟨code,t,refused fail _,quiet⟩

theorem incoming (orig : Original D s ctx m ip r keyPtr a) (bank : Bank D s ctx rows older)
    (window : Window D rows) (dir : req.into = true) (amount : req.amount = n.toNat) :
    Result D s ctx m ip l b r n layout extra a rows older e req := by
  rcases LaneCashIncoming.action orig n with ⟨t,op,step⟩|⟨bad,no⟩
  · by_cases cap : funded (credit a n).cash (money a).fraction
    · refine Or.inl ⟨topUp a (credit a n),t,(LaneCashTopUp.model dir amount).mpr
        (LaneCashDeposit.model.mpr ⟨step.valid,cap,rfl⟩),?_,?_,?_⟩
      · rw [dir];exact op
      · simp [changed,topUp]
      · rw [dir];exact LaneCashReady.incoming orig bank window step
    · refine Or.inr ⟨Or.inl (LaneCashTopUp.unavailable dir amount (.inr cap)),
        if LaneCashDepositLimit.reservation t ip then 6009 else 6012,t,?_,step.quiet⟩
      rw [through,dir,takeStep,ite_eq_left rfl,bind op]
      exact LaneCashDepositLimit.stop orig.shape step cap _ _ _
  · refine Or.inr ⟨Or.inl (LaneCashTopUp.unavailable dir amount (.inl bad)),early ?_ _ _⟩
    rw [dir]
    exact ⟨6009,s,no,rfl⟩

theorem outgoing (orig : Original D s ctx m ip r keyPtr a) (dir : req.into = false)
    (execution : LaneCashRelease.Execution D s ctx m ip l b r n a rows older e req) :
    Result D s ctx m ip l b r n layout extra a rows older e req := by
  rcases execution with ⟨p,u,ok,run,rev,t,scan,done⟩|⟨bad,fail⟩
  · refine Or.inl ⟨p,u,ok,?_,rev,?_⟩
    · rw [dir];exact run
    · rw [dir];exact LaneCashReady.outgoing orig run scan done
  · refine Or.inr ⟨bad,early ?_ _ _⟩
    rw [dir];exact fail

def Services (s : SvmState) (ctx m ip l b n : Ptr) (a : Accounts) (rows : List Raw)
    (older : List Key) (e : Env) :=
  (∃ keys, Site s ctx ip rows older e a keys ∧ Canonical rows keys) ∧
  Reads s ctx ip l b a ∧ Pointers s ctx m ip ∧ Calls s ctx m ip l b n e a

theorem decision (orig : Original D s ctx m ip r keyPtr a) (bank : Bank D s ctx rows older)
    (window : Window D rows) (room : 800 ≤ s.stackSp.toNat)
    (svc : req.into = false → Services s ctx m ip l b n a rows older e)
    (amount : req.amount = n.toNat) :
    Result D s ctx m ip l b r n layout extra a rows older e req := by
  cases dir : req.into with
  | true => exact incoming orig bank window dir amount
  | false =>
    obtain ⟨⟨_,site,canonical⟩,reads,ptrs,calls⟩ := svc dir
    exact outgoing orig dir (LaneCashServices.decision site canonical room bank window orig
      reads ptrs calls dir amount)

end Program.LaneCashDirection
