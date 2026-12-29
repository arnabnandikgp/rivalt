import BankWithdrawalRefusal

namespace Program.BankWithdrawalOccupied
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
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open CollectSearch
variable {bs : List Raw}
open BankWithdrawalTable
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

open BankWithdrawalBook CollectBefore CollectSlot
variable {key : Key} {addr : RiskWire.Keys}
open WithdrawBuffers
variable {bal endBal : Balances} {out : Cross.Stage}
open BankWithdrawalServices BankWithdrawalLayout BankWithdrawalReady
variable (c : Services s p xs len e keys dir map) (busy : ¬ Clear (dataRows s p xs).m)
open BankWithdrawalTerms

include c busy

theorem decision : GovernProof.Success (CashSigned.entry p s) ↔
    BankWithdrawalTerms.Request s p xs len e dir map := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨bal,out,last,yes,_⟩ := BankWithdrawalTerms.committed c busy ok
    exact ⟨bal,out,last,yes⟩
  · rintro ⟨_,_,_,yes⟩
    obtain ⟨post,ok,_⟩ := BankWithdrawalAccept.accepts c busy yes
    exact ⟨post,ok⟩

theorem refused : (¬ BankWithdrawalTerms.Request s p xs len e dir map) ↔
    ∃ code post, CashSigned.entry p s = .err code post ∧
      BankWithdrawalRefusal.Failure s p xs len e dir map code post ∧
      OwnerReceipt.visible s (CashSigned.entry p s) = s := by
  rw [← decision c busy]
  constructor
  · intro no
    obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s) no
    exact ⟨code,post,err,BankWithdrawalRefusal.failed c busy err,rollback⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

theorem settled (ok : CashSigned.entry p s = .ok () post) :
    ∃ bal out endBal, Eligible s p xs len e dir map bal out endBal ∧
      BankWithdrawalTerms.Output c post out endBal ∧
      ∃ rs, (List.range (Wire.read (dataRows s p xs).m.data 150 4)).mapM
        (Cross.inputs e.runtime dir e.clock (context (dataRows s p xs)) (dataRows s p xs).m
          (tailRows s p xs)) = some rs ∧
        WithdrawEntry.Accounting (balances (dataRows s p xs)) endBal
          (word (dataRows s p xs).m 91) (units s p xs len) (Rivalt.Cash.atoms (Portfolio.debt rs)) := by
  obtain ⟨bal,out,endBal,yes,effect⟩ := BankWithdrawalTerms.committed c busy ok
  exact ⟨bal,out,endBal,yes,effect,WithdrawEntry.accounting yes.2.2.2.2.2.2.2⟩

end Program.BankWithdrawalOccupied
