import BankCreateStopCode

namespace Program.BankProtocolTrial
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankProtocolStart BankProtocolDecision CreateProtocol
variable {post : SvmState} {code : Ptr}

def trial (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM UInt8 := do
  let g := accPtr p xs 0
  let d := accPtr p xs 1
  let sys := accPtr p xs 2
  let pid := OwnerPair.program p xs len
  Create.fresh g d sys
  let bs ← setup d pid
  Create.invoke g d sys pid 42 bs.1
  return bs.2

def finish (p : Ptr) (xs : List SerializedAccSpec) (b : UInt8) : SolanaM Unit := do
  let k := AccountView.keyPtr (accPtr p xs 0)
  Create.localKey k
  CreateStore.save (accPtr p xs 1) k b

def run (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM Unit := do
  let b ← trial p xs len
  if xs.length = 3 then finish p xs b
  else CreateWire.extra (accPtr p xs 2) (UInt64.ofNat xs.length - 3) 1 0 0

theorem order (wire : BankObserved.Input s p xs len) (many : 3 ≤ xs.length) (size : 8 ≤ len.toNat) :
    step .protocol p (UInt64.ofNat xs.length) len s = run p xs len s := by
  have eq : UInt64.ofNat xs.length = 3 ↔ xs.length = 3 := by
    rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.wire.lenLt64]
    rfl
  have wide : 8 ≤ len := UInt64.le_iff_toNat_le.mpr size
  have stop (x n : Ptr) : CreateWire.stop x n len 8 1 0 0 = CreateWire.extra x n 1 0 0 := by
    funext v
    simp only [CreateWire.stop,Bind.bind,SolanaM.bind,SolanaM.require,ge_iff_le,decide_eq_true wide,
      ite_true,SolanaM.pure]
  rw [step,CreateWire.protocol,SetupDispatch.advance _ (wire.wire.parse3_valid many)]
  simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,wide,and_true,eq]
  by_cases cnt : xs.length = 3
  · simp only [run,trial,ite_eq_left cnt,GovernRole.assoc,CreateInvoke.pureBind,
      CreateProtocol.parts,CreateProtocol.tail,finish]
  · simp only [run,trial,ite_eq_right cnt,setup,GovernRole.assoc,CreateInvoke.pureBind,stop]
    rfl

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) (post : SvmState) :=
  (xs.length < 3 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (3 ≤ xs.length ∧ (trial p xs len s = .err code post ∨
    ∃ b t, trial p xs len s = .ok b t ∧
      ((3 < xs.length ∧ post = t ∧ (code = 2040 ∨ code = 6000)) ∨
       (xs.length = 3 ∧ finish p xs b t = .err code post))))

theorem failed (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len .protocol)
    (err : CreateWire.entry p s = .err code post) : Failure s p xs len code post := by
  rcases BankCreateStopCode.prefixFailure wire tag err with missing|⟨many,short|⟨size,step⟩⟩
  · exact .inl missing
  · exact False.elim (Nat.not_lt_of_ge (argument tag).1 short.1)
  change 3 ≤ xs.length at many
  refine .inr ⟨many,?_⟩
  rw [order wire many size,run] at step
  cases call : trial p xs len s with
  | err _ _ =>
    simp only [Bind.bind,SolanaM.bind,call] at step
    cases step
    exact .inl rfl
  | ok b t =>
    refine .inr ⟨b,t,rfl,?_⟩
    by_cases cnt : xs.length = 3
    · simp only [Bind.bind,SolanaM.bind,call,ite_eq_left cnt] at step
      exact .inr ⟨cnt,step⟩
    · simp only [Bind.bind,SolanaM.bind,call,ite_eq_right cnt] at step
      rcases BankCreateStopCode.scan (accPtr p xs 2) (UInt64.ofNat xs.length - 3) 1 0 0 t with hit|hit
      all_goals
        rw [hit] at step
        cases step
        exact .inl ⟨by omega,rfl,by decide⟩

end Program.BankProtocolTrial
