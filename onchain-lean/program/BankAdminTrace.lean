import BankAdminCount

namespace Program.BankAdminTrace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTrace OwnerEvents
open BankAdminCheck
open BankAdminAttempt
variable {code : Ptr} {e : Governance.Env}

open BankAdminCount

theorem five : Silent (GovernRoute.five p len xs) := by
  unfold GovernRoute.five
  apply BankTrace.bind (authority _ _ _ _)
  intro
  apply BankTrace.bind (market _ _ _ _ _)
  intro
  split
  · apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (require _ _)
    intro
    apply BankTrace.bind (BankAdminQuiet.status _ _)
    exact fun _ _ => rfl
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankAdminQuiet.configure _ _ _)
  exact fun _ _ => rfl

theorem four (wire : ValidSerializedInput s p xs len) (count : xs.length = 4) :
    observed (Govern.entry p s) = traceOf s := by
  by_cases form : roleForm s p xs len
  · obtain ⟨rfl,tag⟩ := form
    rw [roleEntry wire count tag]
    have first : Silent (root p xs 16) := authority _ _ _ _
    have frame := first s
    cases step : root p xs 16 s with
    | err => rw [step] at frame; exact frame
    | ok _ u =>
      rw [step] at frame
      exact (BankAdminQuiet.role (accPtr p xs 2) (accPtr p xs 3)
        (OwnerPair.program p xs 16) (OwnerPair.message p xs) u).trans frame
  rw [badRole wire count form]
  rfl

theorem refused (wire : ValidSerializedInput s p xs len) (err : Govern.entry p s = .err code t) :
    traceOf t = traceOf s ∧ OwnerReceipt.visible s (Govern.entry p s) = s := by
  refine ⟨?_,by rw [err];rfl⟩
  by_cases a : xs.length = 4
  · have eq := four wire a
    rw [err] at eq
    exact eq
  by_cases b : xs.length = 5
  · have eq := five (p := p) (len := len) (xs := xs) s
    rw [← marketEntry wire b,err] at eq
    exact eq
  by_cases c : xs.length = 6
  · by_cases form : revisionForm s p xs len
    · obtain ⟨rfl,tag⟩ := form
      rw [revisionEntry wire c tag] at err
      exact BankAdminAttempt.six p xs s code t err
    rw [badRevision wire c form] at err
    cases err
    rfl
  rw [other wire a b c] at err
  cases err
  rfl

end Program.BankAdminTrace
