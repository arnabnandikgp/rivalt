import BankAdminInput

namespace Program.BankAdminBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount
open BankOriginal BankAuthority
open GovernCheck Governance
open BankServices

/-! A duplicate slot contains an index, not the account data. Do not
interpret bytes beyond a duplicate as a second copy of a record. -/
def Rule (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (out : GovernContract.Result) :=
  Unique xs ∧ GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) out

variable (runtime : RuntimeInput s p xs len e)
include runtime

theorem decision :
    GovernProof.Success (Govern.entry p s) ↔ ∃ out, Rule s p xs len e out := by
  constructor
  · rintro ⟨t,ok⟩
    have shape := BankAdminBody.required runtime.serialized ok
    have agreement := BankAdminResult.decision (BankAdminInput.input runtime shape)
    obtain ⟨out,rule⟩ := agreement.mp ⟨t,ok⟩
    exact ⟨out,original shape,rule⟩
  · rintro ⟨out,unique,rule⟩
    have shape := BankContractBody.body runtime.id unique rule
    exact (BankAdminResult.decision (BankAdminInput.input runtime shape)).mpr ⟨out,rule⟩

theorem committed (ok : Govern.entry p s = .ok () t) :
    BankRetain.Preserved s t p xs len (BankWindows.targets xs.length) ∧
      ∃ logs, Rule s p xs len e (records t p xs,logs) ∧
        traceOf t = traceOf (OwnerTriple.logged s logs) := by
  have shape := BankAdminBody.required runtime.serialized ok
  have receipt := BankAdminResult.complete (BankAdminInput.input runtime shape)
  rw [ok] at receipt
  obtain ⟨keep,logs,host,trace⟩ := receipt
  exact ⟨keep,logs,⟨original shape,(GovernContract.all ..).mp host⟩,trace⟩

theorem refused (err : Govern.entry p s = .err code t) :
    (¬ ∃ out, Rule s p xs len e out) ∧ traceOf t = traceOf s ∧
      OwnerReceipt.visible s (Govern.entry p s) = s := by
  refine ⟨?_,BankAdminTrace.refused runtime.serialized.wire err⟩
  intro yes
  obtain ⟨_,ok⟩ := (decision runtime).mpr yes
  rw [err] at ok
  contradiction

theorem complete :
    match Govern.entry p s with
    | .ok _ post =>
        BankRetain.Preserved s post p xs len (BankWindows.targets xs.length) ∧
        ∃ logs, Rule s p xs len e (records post p xs,logs) ∧
          traceOf post = traceOf (OwnerTriple.logged s logs)
    | .err _ post =>
        (¬ ∃ out, Rule s p xs len e out) ∧ traceOf post = traceOf s ∧
        OwnerReceipt.visible s (Govern.entry p s) = s := by
  cases step : Govern.entry p s with
  | ok v post => cases v;exact committed runtime step
  | err => exact (refused runtime step).imp_right (fun h => by rw [← step];exact h)

end Program.BankAdminBank
