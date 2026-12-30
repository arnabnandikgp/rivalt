import BankWindows

namespace Program.BankGovern
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankWindows

/-! Compare the host's entire ordered output with a fresh projection
of the observed bank. Rollback is a boundary of this model. -/
def Result (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (step : SvmStep Unit) : Prop :=
  let host := Governance.dispatch e (GovernArgs.arguments (message s p xs len)) (records s p xs)
  match step with
  | .err _ _ => host = none ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Preserved s post p xs len (targets xs.length) ∧
      ∃ logs, host = some (records post p xs,logs) ∧ traceOf post = traceOf (OwnerTriple.logged s logs)

theorem accepted (agree : Result s p xs len e (Govern.entry p s)) :
    GovernProof.Success (Govern.entry p s) ↔
      ∃ out, GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) out := by
  simp only [← GovernContract.all]
  cases step : Govern.entry p s with
  | err c t =>
    rw [step] at agree
    simp [GovernProof.Success,agree.1]
  | ok v t =>
    rw [step] at agree
    obtain ⟨logs,host,_⟩ := agree.2
    cases v
    exact ⟨fun _ => ⟨_,host⟩,fun _ => ⟨t,rfl⟩⟩

theorem refused {ix : Bytes} {as : List Raw}
    (no : ¬ ∃ out, GovernContract.Contract e ix as out) :
    Governance.dispatch e ix as = none := by
  cases eq : Governance.dispatch e ix as with
  | none => rfl
  | some out => exact False.elim (no ⟨_,(GovernContract.all ..).mp eq⟩)

theorem inputs (tab : Preserved s t p xs len (targets xs.length)) (many : 3 ≤ xs.length) :
    row t p xs 0 = row s p xs 0 ∧ row t p xs 1 = row s p xs 1 ∧ row t p xs 2 = row s p xs 2 :=
  ⟨tab.sameRecord 0 (by omega) (by simp [targets]),
    tab.sameRecord 1 (by omega) (by simp [targets]),tab.sameRecord 2 (by omega) (by simp [targets])⟩

theorem four (count : xs.length = 4) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3] := by
  rw [records,count]
  rfl

theorem five (count : xs.length = 5) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4] := by
  rw [records,count]
  rfl

theorem six (count : xs.length = 6) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,row s p xs 5] := by
  rw [records,count]
  rfl

end Program.BankGovern
