import BankDepositStop

namespace Program.BankDepositFailure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open BankDepositStop

theorem failed (h : Contract s p xs len r keys false)
    (err : CashSigned.entry p s = .err code post) : Failure s p xs len code post := by
  obtain ⟨few,many⟩ := limits h.wire.wire
  by_cases small : xs.length < 9
  · rw [few small] at err
    cases err
    exact .inl ⟨small,rfl,rfl⟩
  by_cases large : 255 < xs.length
  · rw [many large] at err
    cases err
    exact .inr (.inl ⟨large,rfl,rfl⟩)
  have fit : Fits xs := ⟨by omega,by omega⟩
  refine .inr (.inr ⟨fit,?_⟩)
  rw [BankCashWire.route h.wire h.selector fit,body] at err
  cases step : inspect (layout p xs len) s with
  | err c t =>
    simp only [Bind.bind,SolanaM.bind,step] at err
    cases err
    exact .inl rfl
  | ok a t =>
    cases a
    refine .inr ⟨t,rfl,?_⟩
    have adv {f : Unit → SolanaM Unit} :
        (inspect (layout p xs len) >>= f) s = f () t := by
      simp only [Bind.bind,SolanaM.bind,step]
    rw [adv] at err
    by_cases wide : 16 ≤ len.toNat
    · have length : SolanaM.require (len >= 16) Err.invalidInstructionData t = .ok () t := by
        have eq : (16:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr wide
        simp [SolanaM.require,eq];rfl
      have sh := checked h.wire (by have := h.room;omega) fit.1 step
      have read : loadU64 (layout p xs len).msg 8 t = .ok (units s p xs len) t :=
        congrArg (fun a => SvmStep.ok a t)
          (BankCashScan.amount h.wire wide ((admission h.toProfile fit.1 sh).frame _ step))
      rw [SetupDispatch.advance _ length,SetupDispatch.advance _ read] at err
      simp only [BankCashScan.move (layout p xs len)] at err
      refine .inr ⟨wide,?_⟩
      by_cases cnt : xs.length = 9
      · rw [cnt] at err
        exact .inr ⟨cnt,scalar h fit.1 step err⟩
      · exact .inl ⟨by omega,extra (layout p xs len) (by omega) h.wire.wire.lenLt64 err⟩
    · have short : SolanaM.require (len >= 16) Err.invalidInstructionData t =
          .err Err.invalidInstructionData t := by
        have less : ¬ (16:Ptr) ≤ len := fun a => wide (UInt64.le_iff_toNat_le.mp a)
        simp [SolanaM.require,less];rfl
      simp only [Bind.bind,SolanaM.bind,short] at err
      cases err
      exact .inl ⟨by omega,rfl,rfl⟩

end Program.BankDepositFailure
