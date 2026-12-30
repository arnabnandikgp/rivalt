import BankWithdrawalTail

namespace Program.BankWithdrawalFrame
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

def writes (xs : List SerializedAccSpec) (i : Nat) :=
  BankCashImage.writes i ∨ (9 ≤ i ∧ (descriptor xs i).dataLen.toNat = 88)

include lo sh eff

theorem preserved :
    BankRetain.Preserved (CollectTable.input s) post p xs len (writes xs) := by
  have tab : BankTable.Table (CollectTable.input s) p xs len :=
    ⟨BankWithdrawalSlot.input c.wire,Nat.le_refl _,c.witnesses.original⟩
  apply BankRetain.preserve tab
  intro j above free
  have margin := free 2 (by omega) (.inl (by simp [BankCashImage.writes]))
  have ledger := free 3 (by omega) (.inl (by simp [BankCashImage.writes]))
  have vault := free 6 (by omega) (.inl (by simp [BankCashImage.writes]))
  have wallet := free 7 (by omega) (.inl (by simp [BankCashImage.writes]))
  rw [sh.margin.width] at margin
  rw [sh.ledger.width] at ledger
  rw [sh.token.vault.size] at vault
  rw [sh.token.wallet.size] at wallet
  apply eff.keep j _ ledger vault wallet
  refine ⟨above,margin,?_,?_⟩
  · change ¬ inSpanNat (lp (layout p xs len)) 76 j at ledger
    unfold inSpanNat at ledger
    unfold CollectLedgerFrame.Outside
    omega
  · intro k size
    change extent xs keys k = 88 at size
    obtain ⟨i,eq,ix,hi,_⟩ := assigned (show 0 < extent xs keys k by omega)
    rw [extent,eq] at size
    change (descriptor xs i).dataLen.toNat = 88 at size
    have miss := free i hi (.inr ⟨ix,size⟩)
    rw [size] at miss
    change j.toNat < (ptr p xs keys k).toNat+48 ∨ (ptr p xs keys k).toNat+88 ≤ j.toNat
    rw [ptr,eq]
    dsimp only
    change ¬ inSpanNat (AccountView.dataPtr (accPtr p xs i)) 88 j at miss
    unfold inSpanNat at miss
    omega

end Program.BankWithdrawalFrame
