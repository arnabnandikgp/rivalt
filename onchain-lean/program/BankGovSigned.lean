import BankGovFrame

namespace Program.BankGovSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankGovFrame BankAuthority
variable {xs : List SerializedAccSpec} {e : Governance.Env} {keys : Nat → Key}

/-- The signature supplies the ordered keys and the full message.
Only the selected fixed tuple is decoded by the independent rule. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) :=
  BankAlias.Distinct keys xs.length ∧
  ∃ out, GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) out

def Refused (s : SvmState) (p : Ptr) :=
  ∃ code post, GovernWire.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (GovernWire.entry p s) = s

structure Effect (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) : Prop where
  identities : ∀ i, i < xs.length → (row s p xs i).account.key = keys i
  distinct : BankAlias.Distinct keys xs.length
  preserved : BankRetain.Preserved s t p xs len (BankWindows.targets xs.length)
  receipt : ∃ logs, GovernContract.Contract e (GovernArgs.arguments (message s p xs len))
    (records s p xs) (records t p xs,logs) ∧ traceOf t = traceOf (OwnerTriple.logged s logs)
  revision : 5 ≤ xs.length →
    word (row s p xs 4) 42 = OwnerMove.amount (message s p xs len) ∧
    (word (row t p xs 4) 42).toNat = (word (row s p xs 4) 42).toNat + 1

theorem quiet (wire : ValidSerializedInput s p xs len) {code : UInt64}
    (err : GovernWire.entry p s = .err code t) : traceOf t = traceOf s := by
  rw [BankGovWire.route wire] at err
  cases bad : BankGovWire.fault s p xs len with
  | some c =>
    obtain ⟨_,_,rejected,silent⟩ := BankGovReject.failure s p xs len c
    simp only [bad,rejected] at err
    cases err
    exact silent
  | none =>
    rw [bad] at err
    exact (BankAdminTrace.refused wire err).1

variable (runtime : BankServices.RuntimeInput s p xs len e) (serial : BankAlias.Canonical xs keys)
include runtime serial

theorem decision :
    GovernProof.Success (GovernWire.entry p s) ↔ Request s p xs len e keys := by
  rw [Request,← BankAlias.decision serial runtime]
  exact exists_congr fun _ => success runtime

theorem committed (ok : GovernWire.entry p s = .ok () t) :
    Effect s t p xs len e keys := by
  have body := (success runtime).mp ok
  obtain ⟨keep,logs,⟨unique,rule⟩,events⟩ := BankAdminBank.committed runtime body
  exact ⟨fun _ h => BankAlias.named serial unique h,(BankAlias.distinct serial).mp unique,keep,
    ⟨logs,rule,events⟩,fun many => BankSequence.advances runtime many body⟩

theorem refused : ¬ Request s p xs len e keys ↔ Refused s p := by
  rw [← decision runtime serial]
  constructor
  · intro no
    cases step : GovernWire.entry p s with
    | ok v t => cases v;exact (no ⟨t,step⟩).elim
    | err c t => exact ⟨c,t,step,quiet runtime.serialized.wire step,by rw [step];rfl⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

theorem complete :
    (Request s p xs len e keys ↔
      ∃ t, GovernWire.entry p s = .ok () t ∧ Effect s t p xs len e keys) ∧
    (¬ Request s p xs len e keys ↔ Refused s p) := by
  refine ⟨⟨?_,?_⟩,refused runtime serial⟩
  · intro yes
    obtain ⟨t,ok⟩ := (decision runtime serial).mpr yes
    exact ⟨t,ok,committed runtime serial ok⟩
  rintro ⟨t,ok,_⟩
  exact (decision runtime serial).mp ⟨t,ok⟩

end Program.BankGovSigned
