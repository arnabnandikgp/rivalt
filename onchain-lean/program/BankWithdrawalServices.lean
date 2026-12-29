import BankWithdrawalFacts

namespace Program.BankWithdrawalServices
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

/- External responses and original account conditions. No assumption
of a successful lookup, portfolio admission, credit or transfer. -/
structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    : Prop extends Profile s p xs len e.runtime keys true where
  witnesses : Witness xs
  space : BankWithdrawalSpace.scratch ≤ s.stackSp.toNat
  clock : s.slot.toNat = e.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = e.clock.time
  backed : Allowed e.runtime (dataRows s p xs) → Custody.backed (balances (dataRows s p xs)).funds = true
  headers : BankWithdrawalMaps.Headers s p xs keys (book s s p xs len e dir map)
  derive : ∀ t, inspect (layout p xs len) s = .ok () t →
    BankWithdrawalMaps.Service t (layout p xs len) (book s t p xs len e dir map)
  settle : ∀ t, inspect (layout p xs len) s = .ok () t →
    SweepInitial.Responses t (layout p xs len) (book s t p xs len e dir map) (units s p xs len)
  transfer : ∀ t u bal out, inspect (layout p xs len) s = .ok () t →
    portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t = .ok () u →
    CollectPrepare.prepare (book s t p xs len e dir map)
      (CashDecoded.input (dataRows s p xs) (args s p xs len) true) = some (bal,out) →
    CashPayout.ResponseAt u u (layout p xs len) (staged (dataRows s p xs) out bal) (units s p xs len)

variable (c : Services s p xs len e keys dir map)

theorem table (c : Services s p xs len e keys dir map) : BankTable.Table s p xs len :=
  ⟨c.wire.wire,c.wire.low,c.witnesses.original⟩

abbrev requestAt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  CashDecoded.input (dataRows s p xs) (args s p xs len) true

include c in
theorem admitted (lo : 9 ≤ xs.length) (pre : inspect (layout p xs len) s = .ok () t) :
    Records (dataRows s p xs) ∧ CashAccounts.authorized e.runtime (context (dataRows s p xs)) ∧
    CollectPrepare.Ordinary (book s t p xs len e dir map) (requestAt s p xs len) := by
  have sh := checked c.wire (by have := c.room;omega) lo pre
  have valid := (admission c.toProfile lo sh).iff.mp ⟨_,pre⟩
  obtain ⟨rec,ok⟩ := (CashProjection.allowed _ (ordinary c.toProfile lo sh valid)).mp valid
  exact ⟨rec,(CashAccounts.check_iff _ _).mp ok,rfl,ok,rfl,rfl,c.backed valid⟩

end Program.BankWithdrawalServices
