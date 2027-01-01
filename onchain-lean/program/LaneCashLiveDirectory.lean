import LaneCashDestinationRule

namespace Program.LaneCashLiveDirectory
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal)
open LaneCashPrior (origin generation shard)
open Governance (Env)
open LaneCashPriorImage (loc)
open LaneCashPageRule (Envelope)
open CollectPoolLocator (Layout Sized)
open TickPath (Pages)
open TickDirectory (Resolved)
open LaneCashPageJournal (start stop)
open TickCell (occupied entry)
open TickAgreement (Context)
variable {a : Accounts} {rows : List Raw} {e : Env} {raw old : Raw} {k : Key} {D : Layout}
    {plan : Plan} {req : Request} {c : Venue.Tick.Cell} {cap : Ptr}

def Assigned (e : Env) (a : Accounts) (rows : List Raw) :=
  ∀ raw c, Venue.Tick.find e a.layout (shard a) (loc a) rows = some (raw,c) →
    c.generation = generation a → 0 < c.count →
      ∃ ms, TickRemainder.Funds c (origin a :: ms)

def Apart (D : Layout) :=
  ∀ k j, D.size k = 4393 → D.size j = 4393 → k ≠ j → TickPath.apart (D.ptr k) (D.ptr j)

def Source (D : Layout) (e : Env) (a : Accounts) (rows : List Raw) (plan : Plan) (old : Raw) :=
  Resolved e a.layout (shard a) (journal plan rows) (start D a old) ∧
  occupied old (loc a).offset ∧ TickInspect.valid (entry old (loc a).offset) (origin a).q ∧
  (entry old (loc a).offset).generation = generation a ∧ 0 < (entry old (loc a).offset).count

theorem original (ok : LaneCashPlan.plan e a rows req = some plan)
    (sz : Sized D rows) (after : Sized D (journal plan rows))
    (prev : Source D e a rows plan old) (assign : Assigned e a rows) :
    ∃ ms, TickRemainder.Funds (entry old (loc a).offset) (origin a :: ms) := by
  obtain ⟨res,occ,_,gen,pos⟩ := prev
  have sel : RiskWire.lookup rows old.account.key = some old :=
    LaneCashPageJournal.back ok sz after res.lookup res.size
  have before : Resolved e a.layout (shard a) rows (start D a old) :=
    ⟨res.key,sel,res.header,res.signed,res.off,res.size⟩
  exact assign _ _ (TickDirectory.found before occ) gen pos

theorem agreed (ok : LaneCashPlan.plan e a rows req = some plan)
    (sz : Sized D rows) (after : Sized D (journal plan rows))
    (prev : Source D e a rows plan old)
    (next : Resolved e a.layout (shard a) (journal plan rows) (stop D a plan raw))
    (rec : TickRule.Indexed a.layout a.execution (start D a old) (stop D a plan raw) cap)
    (assign : Assigned e a rows) (lim : Envelope e a rows) (apart : Apart D) :
    Context e a.layout a.execution (journal plan rows) (start D a old) (stop D a plan raw) cap ∧
    Pages (start D a old) (stop D a plan raw) := by
  have same (eq : old.account.key = raw.account.key) :
      (start D a old).p = (stop D a plan raw).p := congrArg D.ptr eq
  have left := ((after _ (RiskWire.lookup_bound prev.1.lookup).1).trans prev.1.size)
  have right := ((after _ (RiskWire.lookup_bound next.lookup).1).trans next.size)
  have sel := LaneCashPageJournal.back ok sz after next.lookup next.size
  exact ⟨⟨rec,prev.1,next,same,prev.2.1,prev.2.2.1,
      fun _ => original ok sz after prev assign,
      fun _ => lim _ (RiskWire.lookup_bound sel).1 _ next.header next.off⟩,
    BankReleaseDirectory.paired prev.1 next same (apart _ _ left right)⟩

end Program.LaneCashLiveDirectory
