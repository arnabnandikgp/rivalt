import ActivateWire
import BankActivationCodes
import BankGovReject

namespace Program.BankActiveShort
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTrace BankAdminCheck BankActiveQuiet ActivateWire

theorem declaredTrace (p pid : Ptr) : Silent (declared p pid) := by
  unfold declared
  iterate 10
    apply BankTrace.bind (BankGovReject.next _)
    intro
  apply BankTrace.bind (authority _ _ _ _)
  intro
  apply BankTrace.bind (BankActiveQuiet.market _ _ _ _ _)
  intro
  apply BankTrace.bind (writable _ _)
  intro
  apply BankTrace.bind (BankAdminQuiet.risk _ _ _ _)
  intro
  apply BankTrace.bind (insurance _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (lane _ _ _ _)
    intro
  apply BankTrace.bind (layout _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  exact fun _ _ => rfl

theorem marker (q : Ptr) : Silent (remaining q) := by
  unfold remaining
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem shortTrace (p pid n len : Ptr) : Silent (short p pid n len) := by
  unfold short
  apply BankTrace.bind (declaredTrace _ _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  dsimp only
  split
  · apply BankTrace.bind (BankGovReject.next _)
    intro
    apply BankTrace.bind (marker _)
    intro
    split
    · apply BankTrace.bind (BankGovReject.next _)
      intro
      apply BankTrace.bind (marker _)
      exact fun _ _ => rfl
    exact fun _ => rfl
  exact fun _ => rfl

theorem shortFails (p pid n len : Ptr) (s : SvmState) :
    ∃ code t, short p pid n len s = .err code t ∧ traceOf t = traceOf s := by
  have same := shortTrace p pid n len s
  cases eq : short p pid n len s with
  | err c t => rw [eq] at same;exact ⟨c,t,rfl,same⟩
  | ok v t =>
    by_cases h : 12 ≤ n
    · by_cases k : n = 13
      · simp [short,bind_ok_iff,k,SolanaM.fail] at eq
      · simp [short,bind_ok_iff,h,k,SolanaM.fail] at eq
    · simp [short,bind_ok_iff,h,SolanaM.fail] at eq

end Program.BankActiveShort
