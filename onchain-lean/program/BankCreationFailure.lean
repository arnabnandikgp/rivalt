import BankCreationOrder

namespace Program.BankCreationFailure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreationTrial
variable {op : Op} {code : Ptr} {post : SvmState}

/-- A provisional allocation is never a commit. Distinguish a missing account,
a short context, a failed setup, and the three exits after successful setup. -/
def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (code : Ptr) (post : SvmState) :=
  let count := BankCreateWire.count op
  let width := BankCreateWire.width op
  (xs.length < count ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (count ≤ xs.length ∧
    ((len.toNat < contextWidth op ∧ code = Err.invalidInstructionData ∧ post = s) ∨
     (contextWidth op ≤ len.toNat ∧
      (trial p xs len op s = .err code post ∨
       ∃ bs t, trial p xs len op s = .ok bs t ∧
         ((len.toNat < width ∧ code = Err.invalidInstructionData ∧ post = t) ∨
          (width ≤ len.toNat ∧ count < xs.length ∧ (code = 2040 ∨ code = 6000) ∧ post = t) ∨
          (Fits xs len op ∧ finish p xs len op bs t = .err code post))))))

theorem failed (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (err : CreateWire.entry p s = .err code post) : Failure s p xs len op code post := by
  rcases BankCreateStopCode.prefixFailure wire tag err with missing|⟨many,short|⟨size,step⟩⟩
  · exact .inl missing
  · exact .inr ⟨many,.inl short⟩
  refine .inr ⟨many,.inr ⟨size,?_⟩⟩
  have result : BankCreationTrial.run p xs len op s = .err code post := by
    by_cases fits : Fits xs len op
    · rw [valid fits,← route wire tag fits]
      exact err
    · rw [← BankCreationOrder.order wire many fits]
      exact step
  rw [BankCreationTrial.run] at result
  cases call : trial p xs len op s with
  | err _ _ =>
    simp only [Bind.bind,SolanaM.bind,call] at result
    cases result
    exact .inl rfl
  | ok bs t =>
    refine .inr ⟨bs,t,rfl,?_⟩
    simp only [Bind.bind,SolanaM.bind,call] at result
    split at result
    next fits => exact .inr (.inr ⟨fits,result⟩)
    next bad =>
      rcases BankCreationOrder.stop t p xs len op with ⟨narrow,hit⟩|⟨wide,hit|hit⟩
      · rw [hit] at result
        cases result
        exact .inl ⟨narrow,rfl,rfl⟩
      all_goals
        rw [hit] at result
        cases result
        exact .inr (.inl ⟨wide,by omega,by decide,rfl⟩)

theorem refused {request : Prop} (wire : BankObserved.Input s p xs len)
    (tag : Selector s p xs len op)
    (decide : GovernProof.Success (CreateWire.entry p s) ↔ request) :
    (¬ request) ↔ ∃ code v, CreateWire.entry p s = .err code v ∧
      Failure s p xs len op code v ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s := by
  rw [← decide]
  constructor
  · intro no
    obtain ⟨code,v,err,unchanged⟩ := BankShape.rollback no
    exact ⟨code,v,err,failed wire tag err,unchanged⟩
  · rintro ⟨_,_,bad,_⟩ ⟨_,ok⟩
    rw [bad] at ok
    contradiction

end Program.BankCreationFailure
