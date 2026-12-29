import BankAdminQuiet

namespace Program.BankAdminAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTrace OwnerEvents
open BankAdminCheck

/-! In the modeled log service the single event succeeds. All
maintenance refusals occur before it, including the second overflow. -/
def QuietError (f : SolanaM Unit) := ∀ u code v, f u = .err code v → traceOf v = traceOf u

theorem before {α : Type} {f : SolanaM α} {g : α → SolanaM Unit}
    (pre : Silent f) (next : ∀ x, QuietError (g x)) : QuietError (f >>= g) := by
  intro u code v fail
  have first := pre u
  simp only [Bind.bind,SolanaM.bind] at fail
  cases step : f u with
  | err c t =>
    rw [step] at fail first
    cases fail
    exact first
  | ok x t =>
    rw [step] at fail first
    exact (next x t code v fail).trans first

theorem slot : Silent getClockSlot := by
  unfold getClockSlot
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankQuiet.clock _)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ _ => rfl

theorem event (m st a rev : Ptr) (old : UInt16) : QuietError (Govern.event m st a rev old) := by
  unfold Govern.event
  iterate 5
    apply before (fun _ => rfl)
    intro
  apply before slot
  intro
  apply before (fun _ => rfl)
  intro
  apply before (BankQuiet.copy _ _ _)
  intro
  iterate 8
    apply before (fun _ => rfl)
    intro
  intro u code v fail
  unfold sysLogData at fail
  contradiction

theorem revise (m st a ix : Ptr) : QuietError (Govern.revise m st a ix) := by
  unfold Govern.revise
  iterate 11
    apply before (fun _ => rfl)
    intro
  apply before (require _ _)
  intro
  iterate 2
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.bump _ _)
  intro
  apply before (fun _ => rfl)
  intro
  apply before (BankQuiet.bump _ _)
  exact fun _ => event _ _ _ _ _

theorem six (p len : Ptr) (xs : List SerializedAccSpec) : QuietError (GovernRoute.six p len xs) := by
  unfold GovernRoute.six
  apply before (authority _ _ _ _)
  intro
  apply before (market _ _ _ _ _)
  intro
  apply before (f := Govern.live (data p xs 4))
  · unfold Govern.live
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => require _ _
  intro
  apply before (BankAdminQuiet.risk _ _ _ _)
  exact fun _ => revise _ _ _ _

end Program.BankAdminAttempt
