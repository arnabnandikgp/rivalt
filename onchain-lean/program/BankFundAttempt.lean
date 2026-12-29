import BankFundIntegral

namespace Program.BankFundAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}
open WideMemory Epoch FundingWire FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput
variable {old stop now clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}

def Quiet (s : SvmState) (op : SolanaM Unit) :=
  ∀ code t, op s = .err code t → traceOf t = traceOf s

theorem thenQuiet {α : Type} {op : SolanaM α} {k : α → SolanaM Unit}
    (silent : Silent op) (tail : ∀ a u, op s = .ok a u → Quiet u (k a)) :
    Quiet s (op >>= k) := by
  intro code t failed
  have first := silent s
  simp only [Bind.bind,SolanaM.bind] at failed
  cases step : op s with
  | err c u =>
    rw [step] at failed first
    cases failed
    exact first
  | ok a u =>
    rw [step] at failed first
    exact (tail a u step code t failed).trans first

theorem known {α : Type} {op : SolanaM α} {k : α → SolanaM Unit} {a : α}
    (ok : op s = .ok a t) (trace : traceOf t = traceOf s) (tail : Quiet t (k a)) :
    Quiet s (op >>= k) := by
  intro code v failed
  simp only [Bind.bind,SolanaM.bind,ok] at failed
  exact (tail code v failed).trans trace

theorem gate {b : Bool} {err : Ptr} {k : Unit → SolanaM Unit}
    (tail : b = true → Quiet s (k ())) : Quiet s (SolanaM.require b err >>= k) := by
  apply thenQuiet (require b err)
  rintro ⟨⟩ t ok
  obtain ⟨yes,rfl⟩ := (require_ok_iff ..).mp ok
  exact tail yes

theorem index (ap e : Ptr) : Silent (FundIndex.update ap e) := by
  unfold FundIndex.update
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem risk (ap old endWord e : Ptr) : Silent (FundRisk.update ap old endWord e) := by
  unfold FundRisk.update
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankQuiet.bump _ _)
  exact fun _ _ => rfl

end Program.BankFundAttempt
