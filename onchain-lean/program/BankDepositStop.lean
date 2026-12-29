import BankCashStop

namespace Program.BankDepositStop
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

theorem scalar (h : Contract s p xs len r keys false) (cnt : 9 ≤ xs.length)
    (pre : inspect (layout p xs len) s = .ok () t)
    (err : CashRoute.scalar (layout p xs len) (units s p xs len) false t = .err code post) :
    BankCashStop.Stop s t (layout p xs len) (dataRows s p xs) (units s p xs len) false code post := by
  have sh := checked h.wire (by have := h.room;omega) cnt pre
  have check := admission h.toProfile cnt sh
  have yes := check.iff.mp ⟨_,pre⟩
  have auth := ((CashProjection.authorized r (ordinary h.toProfile cnt sh yes)).mp yes).2
  have im := linked h.toProfile cnt sh
  have space := (BankCashOrder.space h.toProfile cnt sh).1
  have frame := check.frame _ pre
  exact BankCashStop.failed im (BankCashOrder.order h.toProfile cnt sh) frame auth yes.2.2.2.2.2.2.1
    (fun ready => CashSPL.transferRule im space frame pre ready (h.bank sh)) err

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) (post : SvmState) :=
  let x := layout p xs len
  (xs.length < 9 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (255 < xs.length ∧ code = 6011 ∧ post = s) ∨
  (Fits xs ∧ (inspect x s = .err code post ∨
    ∃ t, inspect x s = .ok () t ∧
      ((len.toNat < 16 ∧ code = Err.invalidInstructionData ∧ post = t) ∨
       (16 ≤ len.toNat ∧
        ((9 < xs.length ∧ (code = 2040 ∨ code = 6000) ∧ post = t) ∨
         (xs.length = 9 ∧ BankCashStop.Stop s t x (dataRows s p xs) (units s p xs len) false code post))))))

theorem extra (x : Slots) (many : 9 < xs.length) (bound : xs.length < 2^64)
    (bad : (do
      let extra ← CashSigned.remaining x.m x.tok (UInt64.ofNat xs.length) false
      CashWitness.choose x n (UInt64.ofNat xs.length) false
      if extra == 0 then CashRoute.scalar x n false else SolanaM.require false 6028 : SolanaM Unit) t = .err code post) :
    (code = 2040 ∨ code = 6000) ∧ post = t := by
  have ne : UInt64.ofNat xs.length ≠ 9 := by
    intro eq
    have same := congrArg UInt64.toNat eq
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound] at same
    exact (Nat.ne_of_gt many) same
  have no : CashWitness.choose x n (UInt64.ofNat xs.length) false t = .err 6000 t := by
    simp [CashWitness.choose,SolanaM.require,ne];rfl
  rcases BankCashScan.deposit x (UInt64.ofNat xs.length) t with a|a <;>
    simp only [Bind.bind,SolanaM.bind,a,no] at bad <;> cases bad <;> simp

end Program.BankDepositStop
