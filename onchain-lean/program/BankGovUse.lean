import BankGovSpec

namespace Program.BankGovUse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankAuthority BankGovFrame Governance
variable {xs : List SerializedAccSpec} {e : Governance.Env}

/-- Only the last nine data bytes can change. A second application of
the same authorized update at the same clock is idempotent. -/
def Installed (before after : Raw) (expiry now : Int) :=
  after.account = before.account ∧ after.data.length = 88 ∧
  after.data.take 79 = before.data.take 79 ∧ FundingWire.int after 79 8 = expiry ∧
  byte after 87 = (if expiry = 0 then 0 else 1) ∧ renew after expiry now = some after

variable (runtime : BankServices.RuntimeInput s p xs len e) (ok : GovernWire.entry p s = .ok () t)
include runtime ok

theorem role (count : xs.length = 4) :
    Installed (row s p xs 3) (row t p xs 3)
      (RiskWire.signed ((message s p xs len).take 16) 8 8) e.clock.time := by
  have body := (success runtime).mp ok
  have input := BankAdminInput.input runtime (BankAdminBody.required runtime.serialized body)
  have form := BankAdminResult.selected input body
  rcases form with ⟨_,wide,tag⟩|⟨n,_⟩|⟨n,_⟩|⟨n,_⟩
  · have update := BankGovernPost.updated (input.role count wide tag) body
    have change : GovernContract.RoleChange e _ _ _ _ _ _ := update.2
    obtain ⟨_,size,record,_,_,valid,eq⟩ := change
    simp only [Prod.mk.injEq,List.cons.injEq,and_true,true_and] at eq
    exact RoleUse.written record.2.2.1 (RoleUse.signedRange _ size) (renewal.mpr ⟨valid,eq⟩)
  all_goals omega

/-- Shared time and enabled checks for reporter sampling, a guardian
using a role directly, and a guardian issuing a shorter-lived permit. -/
theorem current (count : xs.length = 4) (now : Int) :
    let a := row t p xs 3
    let expiry := RiskWire.signed ((message s p xs len).take 16) 8 8
    (byte a 87 = 1 ∧ now < FundingWire.int a 79 8 ↔ expiry ≠ 0 ∧ now < expiry) ∧
    (∀ permit : Int, byte a 87 = 1 → now < permit → permit ≤ FundingWire.int a 79 8 →
      expiry ≠ 0 ∧ now < expiry) := by
  obtain ⟨_,_,_,time,flag,_⟩ := role runtime ok count
  dsimp only
  rw [time,flag]
  split
  · rename_i zero
    simp [zero]
  · rename_i ne
    simp [ne]
    intros
    omega

theorem market (count : xs.length = 5) :
    traceOf t = traceOf s ∧ BankMarketRead.Fields (GovernArgs.arguments (message s p xs len))
      (row s p xs 3) (row s p xs 4) (row t p xs 3) (row t p xs 4) := by
  have body := (success runtime).mp ok
  have input := BankAdminInput.input runtime (BankAdminBody.required runtime.serialized body)
  exact BankMarketRead.readback count (BankAdminResult.complete input) body

theorem maintenance (count : xs.length = 6) :
    let ix := GovernArgs.arguments (message s p xs len)
    let snap := row t p xs 5
    word snap 169 = word (row t p xs 4) 42 ∧
    word (row s p xs 5) 169 ≠ word (row t p xs 4) 42 ∧
    (word snap 230).toNat = (word (row s p xs 5) 230).toNat + 1 ∧
    read (row t p xs 3).data 81 2 = read ix 16 2 ∧ read snap.data 179 2 = read ix 16 2 ∧
    read snap.data 181 49 = read (row s p xs 5).data 181 49 ∧
    read snap.data 238 5 = read (row s p xs 5).data 238 5 := by
  have body := (success runtime).mp ok
  have input := BankAdminInput.input runtime (BankAdminBody.required runtime.serialized body)
  rcases BankAdminResult.selected input body with ⟨n,_⟩|⟨n,_⟩|⟨n,_⟩|⟨_,wide,tag⟩
  · omega
  · omega
  · omega
  exact (BankRevision.counters (input.risk count wide tag) body).2

variable (many : 5 ≤ xs.length)
include many

/-- A revision-bound reader cannot reuse a snapshot of the previous state. -/
theorem stale (a : Raw) (prior : word a 169 = word (row s p xs 4) 42) :
    word a 169 ≠ word (row t p xs 4) 42 := by
  rw [prior]
  exact BankSequence.invalidates runtime many ((success runtime).mp ok)

theorem activation (a : Raw) (prior : word a 169 = word (row s p xs 4) 42)
    (clock : RiskWire.Clock) (revision : UInt64) :
    Activation.activate clock (row t p xs 4) a revision = none := by
  cases eq : Activation.activate clock (row t p xs 4) a revision with
  | none => rfl
  | some pair =>
    obtain ⟨x,y⟩ := pair
    obtain ⟨_,matchRev,ordinary,_⟩ := Activation.activate_iff.mp eq
    simp only [Activation.ordinary,Bool.and_eq_true,beq_iff_eq] at ordinary
    have different := stale runtime ok many a prior
    rw [matchRev] at different
    grind

theorem repeatEdit {ys : List SerializedAccSpec} {q width : Ptr} {env : Governance.Env}
    (later : BankServices.RuntimeInput u q ys width env) (edit : 5 ≤ ys.length)
    (same : OwnerMove.amount (message u q ys width) = OwnerMove.amount (message s p xs len))
    (now : word (row u q ys 4) 42 = word (row t p xs 4) 42) :
    BankGovSigned.Refused u q := by
  obtain ⟨_,_,err,_⟩ := BankObsolete.competing runtime many ((success runtime).mp ok) later edit same now
  cases step : GovernWire.entry q u with
  | err c w => exact ⟨c,w,step,BankGovSigned.quiet later.serialized.wire step,by rw [step];rfl⟩
  | ok v w =>
    cases v
    have yes := (success later).mp step
    rw [err] at yes
    contradiction

end Program.BankGovUse
