import BankWithdrawalStop

namespace Program.BankWithdrawalRefusal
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
open BankWithdrawalPrefix BankWithdrawalStop

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (code : Ptr) (post : SvmState) :=
  Early s p xs len code post ∨ ∃ t, Reached s p xs len t ∧
    ((¬ BankWithdrawalStart.idle (dataRows s p xs).m ∧ code = 6042 ∧ post = t) ∨
      (BankWithdrawalStart.idle (dataRows s p xs).m ∧
        ((73 < xs.length ∧ code = 6011 ∧ post = CollectAllocate.prepare t (layout p xs len)) ∨
        (xs.length ≤ 73 ∧ Halt s t p xs len e dir map code post))))

include c busy

theorem failed (err : CashSigned.entry p s = .err code post) :
    Failure s p xs len e dir map code post := by
  rcases prefixResult c.toProfile with ⟨_,_,eq,f⟩|⟨t,req⟩
  · rw [err] at eq
    cases eq
    exact .inl f
  refine .inr ⟨t,req,?_⟩
  obtain ⟨fit,wide,pre⟩ := req
  have view := BankWithdrawalRoute.margin c.toProfile fit.1 pre
  by_cases idle : BankWithdrawalStart.idle (dataRows s p xs).m
  · refine .inr ⟨idle,?_⟩
    by_cases hi : xs.length ≤ 73
    · exact .inr ⟨hi,BankWithdrawalStop.failed c busy ⟨fit.1,hi⟩ idle pre wide err⟩
    have sh := checked c.wire (by have := c.room;omega) fit.1 pre
    have f := (admission c.toProfile fit.1 sh).frame _ pre
    have scan := BankCashRemaining.result c.wire f fit.1 view rfl (w := true) (fun _ => idle) c.witnesses.original
    rw [dite_eq_left (BankCashRemaining.original c.witnesses.original)] at scan
    have many : 64 < (UInt64.ofNat xs.length-9).toNat := by
      have id : (UInt64.ofNat xs.length).toNat = xs.length := by
        rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt c.wire.wire.lenLt64]
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by change 9 ≤ _;omega)),
        show (9:Ptr).toNat = 9 by rfl]
      omega
    rw [BankWithdrawalRoute.route c.toProfile fit wide pre,BankWithdrawalStart.run,
      SetupDispatch.advance _ scan] at err
    simp only [Bind.bind,SolanaM.bind,BankWithdrawalLimit.tooMany _ view idle busy many] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩
  · rw [BankWithdrawalRoute.route c.toProfile fit wide pre,BankWithdrawalStart.active view idle] at err
    cases err
    exact .inl ⟨idle,rfl,rfl⟩

end Program.BankWithdrawalRefusal
