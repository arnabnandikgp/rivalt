import BankWithdrawalMeta

namespace Program.BankWithdrawalTail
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
variable {seen : Ptr} {q : UInt8}

open BankWithdrawalTable BankWithdrawalServices BankWithdrawalTerms
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

open BankWithdrawalLayout CollectPoolLocator
variable {st out : Cross.Stage} {bal endBal : Balances}

open BankWithdrawalMeta
variable (tab : BankTable.Table s p xs len) (canon : BankAlias.Canonical xs keys)
include tab canon

theorem segmentRead (items : List Raw)
    (lo : 9 ≤ i) (hi : i+m ≤ xs.length)
    (same : (segment s p xs i m).map identityOnly = items.map identityOnly)
    (size : Sized (zone tab keys) items) (stored : Data (zone tab keys) post items) :
    segment post p xs i m = items := by
  induction m generalizing i items with
  | zero =>
    simp [segment] at same
    simp [segment,same]
  | succ m ih =>
    have step (z : SvmState) :
        segment z p xs i (m+1) = BankTable.record z p xs i :: segment z p xs (i+1) m := by
      rw [segment,List.range'_succ,List.map_cons];rfl
    rw [step] at same ⊢
    cases items with
    | nil => simp at same
    | cons a rest =>
      simp only [List.map_cons,List.cons.injEq] at same
      have id := BankWithdrawalLayout.identity tab canon (i := i) lo (by omega)
      have eq := congrArg (fun q : Raw => q.account.key) same.1
      change (BankTable.record s p xs i).account.key = a.account.key at eq
      dsimp only at id
      rw [eq,BankTable.size] at id
      have data := stored a (by simp)
      rw [id.1] at data
      have read := BankCashImage.updated (s := s) (i := i) data
        ((size a (by simp)).symm.trans id.2)
      have copy := congrArg (fun q : Raw => {q with data := a.data}) same.1
      change {BankTable.record s p xs i with data := a.data} = a at copy
      rw [read,copy,ih rest (by omega) (by omega) same.2
        (fun a mem => size a (List.mem_cons_of_mem _ mem))
        (fun a mem => stored a (List.mem_cons_of_mem _ mem))]

end Program.BankWithdrawalTail
