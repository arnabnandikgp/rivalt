import BankProtocolDecision

namespace Program.BankCreateStopCode
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

theorem scan (x n : Ptr) (a b c : UInt8) (s : SvmState) :
    CreateWire.extra x n a b c s = .err 2040 s ∨
    CreateWire.extra x n a b c s = .err 6000 s := by
  rw [CreateWire.extra]
  split
  · exact .inr rfl
  next h =>
    obtain ⟨y,step⟩ : ∃ y, AccountView.nextCursor x s = .ok y s := by
      simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
      split <;> exact ⟨_,rfl⟩
    simp only [Bind.bind,SolanaM.bind,step,rawLoadU8,SolanaM.require]
    by_cases bad : (s.readU8 y == 0 || s.readU8 y == a || s.readU8 y == b || s.readU8 y == c) = true
    · simp only [bad,Bool.not_true, Bool.false_eq_true,ite_false]
      exact .inl rfl
    · have good := Bool.eq_false_iff.mpr bad
      simp only [good,Bool.not_false,ite_true]
      exact scan y (n-1) a b c s
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  rw [UInt64.toNat_sub_of_le,show (1:Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)


theorem rejected (x n len width : Ptr) (a b c : UInt8) (s : SvmState) :
    (len < width ∧ CreateWire.stop x n len width a b c s = .err Err.invalidInstructionData s) ∨
    (width ≤ len ∧ (CreateWire.stop x n len width a b c s = .err 2040 s ∨
      CreateWire.stop x n len width a b c s = .err 6000 s)) := by
  by_cases valid : width ≤ len
  · have ready : SolanaM.require (len >= width) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true valid,ite_true,SolanaM.pure]
    rw [CreateWire.stop,SetupDispatch.advance _ ready]
    exact .inr ⟨valid,scan x n a b c s⟩
  · refine .inl ⟨UInt64.lt_iff_toNat_lt.mpr (Nat.lt_of_not_ge (mt UInt64.le_iff_toNat_le.mpr valid)),?_⟩
    simp only [CreateWire.stop,Bind.bind,SolanaM.bind,SolanaM.require,ge_iff_le,
      decide_eq_true_eq,valid,ite_false,SolanaM.fail]

variable {op : Op} {code : Ptr} {post : SvmState}
theorem prefixFailure (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (err : CreateWire.entry p s = .err code post) :
    (xs.length < BankCreateWire.count op ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
    (BankCreateWire.count op ≤ xs.length ∧
      ((len.toNat < contextWidth op ∧ code = Err.invalidInstructionData ∧ post = s) ∨
        (contextWidth op ≤ len.toNat ∧ step op p (UInt64.ofNat xs.length) len s = .err code post))) := by
  rw [BankCreateWire.decode wire tag] at err
  split at err
  next many =>
    refine .inr ⟨many,?_⟩
    split at err
    next wide => exact .inr ⟨wide,err⟩
    next narrow =>
      cases err
      exact .inl ⟨by omega,rfl,rfl⟩
  next missing =>
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩

end Program.BankCreateStopCode
