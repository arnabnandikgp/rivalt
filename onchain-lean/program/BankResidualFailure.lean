import BankResidualLink

namespace Program.BankResidualFailure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}
open RegisterResidualRoute (domainPtr margin dst payer)
open BankResidualArea


variable {code : Ptr}

def allocate (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM UInt8 := do
  Create.fresh (payer p xs) (dst p xs) (accPtr p xs 4)
  beginAt p xs len
  let bs ← RegisterResidualRoute.setup (domainPtr p xs) (margin p xs) (dst p xs) (pidAt p xs len)
  Create.invoke (payer p xs) (dst p xs) (accPtr p xs 4) (pidAt p xs len) 100 bs.1
  return bs.2

abbrev guard (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  RegisterResidual.guards (domainPtr p xs) (margin p xs) (pidAt p xs len)

abbrev finish (p : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  RegisterResidual.save (domainPtr p xs) (margin p xs) (dst p xs) b

def run (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM Unit := do
  let b ← allocate p xs len
  if xs.length = 5 then
    guard p xs len
    finish p xs b
  else
    RegisterWire.extra (accPtr p xs 4) 3 (UInt64.ofNat xs.length-5) false

theorem beginStep (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len .residual)
    (many : 5 ≤ xs.length) : RegisterWire.entry p s = run p xs len s := by
  have eq : (UInt64.ofNat xs.length == 5) = true ↔ xs.length = 5 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt wire.wire.lenLt64,show (5:Ptr).toNat = 5 by rfl]
  have wide : BankRegWire.width .residual ≤ len.toNat := (argument tag).1
  rw [BankRegWire.decode wire tag,BankRegWire.count,ite_eq_left many,ite_eq_left wide,
    step,RegisterWire.residual,SetupDispatch.advance _ (wire.wire.parse5_valid many),run]
  by_cases count : xs.length = 5
  · simp only [count,ite_true,RegisterResidualRoute.parts,allocate,
      GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · simp only [eq,ite_eq_right count,Register.prepareResidual,allocate,
      beginAt,RegisterResidualRoute.before,RegisterResidualRoute.setup,
      GovernRole.assoc,CreateInvoke.pureBind]

def Refusal (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (code : Ptr) (post : SvmState) :=
  (xs.length < 5 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (5 ≤ xs.length ∧
    (allocate p xs len s = .err code post ∨
    ∃ b t, allocate p xs len s = .ok b t ∧
      ((5 < xs.length ∧ post = t ∧ (code = 2040 ∨ code = 6000)) ∨
        (xs.length = 5 ∧
          (guard p xs len t = .err code post ∨
          ∃ u, guard p xs len t = .ok () u ∧ finish p xs b u = .err code post)))))

theorem failed (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len .residual)
    (err : RegisterWire.entry p s = .err code post) :
    Refusal s p xs len code post := by
  by_cases many : 5 ≤ xs.length
  · refine .inr ⟨many,?_⟩
    rw [beginStep wire tag many,run] at err
    cases prefixStep : allocate p xs len s with
    | err _ _ =>
      simp only [Bind.bind,SolanaM.bind,prefixStep] at err
      cases err
      exact .inl rfl
    | ok b t =>
      refine .inr ⟨b,t,rfl,?_⟩
      by_cases eq : xs.length = 5
      · refine .inr ⟨eq,?_⟩
        cases check : guard p xs len t with
        | err _ _ =>
          simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_left eq,check] at err
          cases err
          exact .inl rfl
        | ok r u =>
          cases r
          simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_left eq,check] at err
          exact .inr ⟨u,rfl,err⟩
      · simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_right eq] at err
        rcases BankRegPrefix.scan (accPtr p xs 4) 3 (UInt64.ofNat xs.length-5) false t with hit|hit
        all_goals
          rw [hit] at err
          cases err
          exact .inl ⟨by omega,rfl,by decide⟩
  · rw [BankRegWire.decode wire tag,BankRegWire.count,ite_eq_right many] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩

end Program.BankResidualFailure
