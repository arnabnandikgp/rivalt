import BankWithdrawalLayout

namespace Program.BankWithdrawalBuffers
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
open CollectPoolLocator
variable {key : Key}
open BankWithdrawalIndex
variable (tab : BankTable.Table s p xs len)
open BankWithdrawalLayout

include tab

theorem located (room : 248 ≤ s.stackSp.toNat) (canon : BankAlias.Canonical xs keys) (lo : 9 ≤ i) (hi : i+m ≤ xs.length) :
    Located (zone tab keys).ptr (accPtr p xs i) (segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have wire : BankObserved.Input s p xs len := ⟨tab.wire,tab.below,room⟩
    rw [segment,List.range'_succ,List.map_cons,Located,
      BankWithdrawalSlot.following wire idx (tab.original _ idx) (initial s)]
    exact ⟨(BankWithdrawalLayout.identity tab canon lo idx).1,ih (by omega) (by omega)⟩

theorem buffers (h : Profile s p xs len e.runtime keys true) (lo : 9 ≤ xs.length)
    (pre : inspect (layout p xs len) s = .ok () t) :
    CollectPoolSweep.Buffers (zone tab keys) t (layout p xs len)
      (BankWithdrawalBook.book s t p xs len e dir map) := by
  have sh := checked h.wire (by have := h.room;omega) lo pre
  have ord := BankCashOrder.order h lo sh
  have f := (admission h lo sh).frame _ pre
  refine ⟨?_,ord.ml,?_,sized tab h.canonical⟩
  · have endAt := BankRegion.ends tab (i := 3) (j := 9) (by omega) (by decide) lo
    rw [sh.ledger.width] at endAt
    exact endAt
  · intro tok entry
    have eq := (advance entry).symm.trans (BankWithdrawalCursor.next h.wire f (i := 8) (by omega))
    rw [(SvmStep.ok.inj eq).1]
    exact located tab h.wire.room h.canonical (i := 9) (m := xs.length-9) (by decide) (by omega)

end Program.BankWithdrawalBuffers
