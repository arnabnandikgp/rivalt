import BankExecOutcome

namespace Program.BankExecFailure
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

variable {code : Ptr}
def allocation (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  Register.execution (accPtr p xs 0) (accPtr p xs (dest op-1))
    (accPtr p xs (dest op)) (accPtr p xs (system op)) (OwnerPair.program p xs len)

def guard (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  let pid := OwnerPair.program p xs len
  if op matches .cross then RegisterCross.guards (accPtr p xs 1) pid
  else RegisterPositionGuard.guards (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) pid

def finish (p : Ptr) (xs : List SerializedAccSpec) (op : Op) :=
  if op matches .cross then RegisterCross.finish (accPtr p xs 1) (accPtr p xs 2)
  else RegisterPosition.complete (accPtr p xs 1) (accPtr p xs 3) (accPtr p xs 4)

def run (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Unit := do
  allocation p xs len op
  if xs.length = BankRegWire.count op then
    guard p xs len op
    finish p xs op
  else
    RegisterWire.extra (accPtr p xs (system op)) (UInt64.ofNat (dest op))
      (UInt64.ofNat xs.length - UInt64.ofNat (BankRegWire.count op)) false

theorem beginStep (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (kind : op = .cross ∨ op = .position) (many : BankRegWire.count op ≤ xs.length) :
    RegisterWire.entry p s = run p xs len op s := by
  have wide : BankRegWire.width op ≤ len.toNat := by
    rcases kind with rfl|rfl <;> exact (argument tag).1
  have eq : (UInt64.ofNat xs.length == UInt64.ofNat (BankRegWire.count op)) = true ↔
      xs.length = BankRegWire.count op := by
    rw [beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt wire.wire.lenLt64,show (UInt64.ofNat (BankRegWire.count op)).toNat =
        BankRegWire.count op by cases op <;> rfl]
  rw [BankRegWire.decode wire tag,ite_eq_left many,ite_eq_left wide]
  by_cases exactCount : xs.length = BankRegWire.count op
  · rw [run,ite_eq_left exactCount]
    rcases kind with rfl|rfl
    · rw [step,RegisterWire.cross,SetupDispatch.advance _ (wire.wire.parse4_valid many)]
      have h := eq.mpr exactCount
      change (UInt64.ofNat xs.length == 4) = true at h
      simp only [h,ite_true,Register.cross,guard,finish,RegisterCross.guards,RegisterCross.ready,
        GovernRole.assoc]
      rfl
    · rw [step,RegisterWire.position,SetupDispatch.advance _ (wire.wire.parse6_valid many)]
      have h := eq.mpr exactCount
      change (UInt64.ofNat xs.length == 6) = true at h
      simp only [h,ite_true,RegisterPosition.parts]
      rfl
  · rw [run,ite_eq_right exactCount]
    have no := mt eq.mp exactCount
    rcases kind with rfl|rfl
    · change ¬ (UInt64.ofNat xs.length == 4) = true at no
      rw [step,RegisterWire.cross,SetupDispatch.advance _ (wire.wire.parse4_valid many)]
      simp only [no]
      rfl
    · change ¬ (UInt64.ofNat xs.length == 6) = true at no
      rw [step,RegisterWire.position,SetupDispatch.advance _ (wire.wire.parse6_valid many)]
      simp only [no]
      rfl

def Refusal (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (code : Ptr) (post : SvmState) :=
  let count := BankRegWire.count op
  (xs.length < count ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (count ≤ xs.length ∧
    (allocation p xs len op s = .err code post ∨
    ∃ t, allocation p xs len op s = .ok () t ∧
      ((count < xs.length ∧ post = t ∧ (code = 2040 ∨ code = 6000)) ∨
        (xs.length = count ∧
          (guard p xs len op t = .err code post ∨
          ∃ u, guard p xs len op t = .ok () u ∧ finish p xs op u = .err code post)))))

theorem failed (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (kind : op = .cross ∨ op = .position) (err : RegisterWire.entry p s = .err code post) :
    Refusal s p xs len op code post := by
  by_cases many : BankRegWire.count op ≤ xs.length
  · refine .inr ⟨many,?_⟩
    rw [beginStep wire tag kind many,run] at err
    cases prefixStep : allocation p xs len op s with
    | err _ _ =>
      simp only [Bind.bind,SolanaM.bind,prefixStep] at err
      cases err
      exact .inl rfl
    | ok r t =>
      cases r
      refine .inr ⟨t,rfl,?_⟩
      by_cases eq : xs.length = BankRegWire.count op
      · refine .inr ⟨eq,?_⟩
        cases check : guard p xs len op t with
        | err _ _ =>
          simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_left eq,check] at err
          cases err
          exact .inl rfl
        | ok r u =>
          cases r
          simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_left eq,check] at err
          exact .inr ⟨u,rfl,err⟩
      · simp only [Bind.bind,SolanaM.bind,prefixStep,ite_eq_right eq] at err
        rcases BankRegPrefix.scan (accPtr p xs (system op)) (UInt64.ofNat (dest op))
          (UInt64.ofNat xs.length - UInt64.ofNat (BankRegWire.count op)) false t with hit|hit
        all_goals
          rw [hit] at err
          cases err
          exact .inl ⟨by omega,rfl,by decide⟩
  · rw [BankRegWire.decode wire tag,ite_eq_right many] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩

end Program.BankExecFailure
