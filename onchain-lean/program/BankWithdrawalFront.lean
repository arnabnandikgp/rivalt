import BankWithdrawalFrame

namespace Program.BankWithdrawalFront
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

open BankWithdrawalIndex WithdrawBuffers
variable (c : Services s p xs len e keys dir map)
    (lo : 9 ≤ xs.length) (sh : Shape xs (receiver s p xs len))
    (eff : WithdrawOutput.Effect (zone (BankWithdrawalServices.table c) keys) s post
      (layout p xs len) (dataRows s p xs) out (units s p xs len) endBal)

open BankWithdrawalMeta BankWithdrawalFrame

include lo sh eff

theorem front (size : out.margin.data.length = 1698)
    (same : identityOnly (dataRows s p xs).m = identityOnly out.margin) :
    rows (dataRows post p xs) =
      CashWire.apply ((rows (dataRows s p xs)).set 2 out.margin) endBal := by
  have im := linked c.toProfile lo sh
  have unchanged (j : Nat) (low : j < 9) (skip : ¬ BankCashImage.writes j) :
      BankTable.record post p xs j = BankTable.record s p xs j :=
    (preserved c lo sh eff).sameRecord j (by omega)
      (by simp [BankWithdrawalFrame.writes,skip,Nat.not_le.mpr low])
  have m := BankCashImage.updated (s := s) (i := 2) eff.margin (by
    rw [CashStore.margin,length64,length64,size,sh.margin.width]
    · omega
    · rw [length64 _ _ _ (by omega)];omega)
  have copy := congrArg (fun x : Raw => {x with data := CashStore.margin out.margin endBal}) same
  change {BankTable.record s p xs 2 with data := CashStore.margin out.margin endBal} =
    {out.margin with data := CashStore.margin out.margin endBal} at copy
  have l := BankCashImage.updated (s := s) (i := 3) eff.ledger
    ((ledgerReadback _ _ im.ls).1.trans sh.ledger.width.symm)
  have v := BankCashImage.updated (s := s) (i := 6) eff.vault (by
    have sz := im.vs
    rw [length64 _ _ _ (by omega),sz,sh.token.vault.size])
  have a := BankCashImage.updated (s := s) (i := 7) eff.wallet (by
    have sz := im.ws
    rw [length64 _ _ _ (by omega),sz,sh.token.wallet.size])
  simp only [dataRows,m,copy,l,v,a,unchanged 0 (by decide) (by simp [BankCashImage.writes]),
    unchanged 1 (by decide) (by simp [BankCashImage.writes]),
    unchanged 4 (by decide) (by simp [BankCashImage.writes]),
    unchanged 5 (by decide) (by simp [BankCashImage.writes]),
    unchanged 8 (by decide) (by simp [BankCashImage.writes])]
  rfl

end Program.BankWithdrawalFront
