import BankWithdrawalReadback

namespace Program.BankWithdrawalSigned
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

variable (c : BankWithdrawalDecision.Context s p xs len e keys dir map)

def Output (c : BankWithdrawalDecision.Context s p xs len e keys dir map) (post : SvmState) :=
  (Clear (dataRows s p xs).m ∧ BankCashTerms.Output s post p xs len e.runtime true) ∨
  ∃ (busy : ¬ Clear (dataRows s p xs).m) (distinct : BankAlias.Distinct keys xs.length)
      (bal : Balances) (out : Cross.Stage) (endBal : Balances),
    Eligible s p xs len e dir map bal out endBal ∧
    BankWithdrawalTerms.Output (BankWithdrawalDecision.occupied c busy distinct) post out endBal ∧
    BankRetain.Preserved (CollectTable.input s) post p xs len (BankWithdrawalFrame.writes xs) ∧
    records post p xs = (WithdrawHost.success (dataRows s p xs) out (units s p xs len) s.slot endBal).post ∧
    ∃ rs, (List.range (Wire.read (dataRows s p xs).m.data 150 4)).mapM
      (Cross.inputs e.runtime dir e.clock (context (dataRows s p xs)) (dataRows s p xs).m
        (tailRows s p xs)) = some rs ∧
      WithdrawEntry.Accounting (balances (dataRows s p xs)) endBal
        (word (dataRows s p xs).m 91) (units s p xs len) (Rivalt.Cash.atoms (Portfolio.debt rs))

def Receipt (c : BankWithdrawalDecision.Context s p xs len e keys dir map) : SvmStep Unit → Prop
  | .ok _ post => BankWithdrawalDecision.Request s p xs len e keys dir map ∧ Output c post
  | .err code post => ¬ BankWithdrawalDecision.Request s p xs len e keys dir map ∧
      BankWithdrawalDecision.Failure s p xs len e keys dir map code post ∧
      OwnerReceipt.visible s (.err code post) = s

include c

theorem committed (ok : CashSigned.entry p s = .ok () post) : Output c post := by
  by_cases flat : Clear (dataRows s p xs).m
  · exact .inl ⟨flat,(BankWithdrawalFlat.committed (c.flat flat) flat ok).2⟩
  have unique := BankWitnessOriginal.required c.toProfile c.first flat ok
  have svc := BankWithdrawalDecision.occupied c flat unique
  obtain ⟨bal,out,endBal,req,eff,accounting⟩ := BankWithdrawalOccupied.settled svc flat ok
  have back := BankWithdrawalReadback.readback svc flat ok req eff
  exact .inr ⟨flat,unique,bal,out,endBal,req,eff,back.1,back.2,accounting⟩

theorem complete : Receipt c (CashSigned.entry p s) := by
  cases op : CashSigned.entry p s with
  | ok a t =>
    cases a
    exact ⟨(BankWithdrawalDecision.decision c).mp ⟨t,op⟩,committed c op⟩
  | err a t =>
    have fail := BankWithdrawalDecision.failed c op
    exact ⟨(BankWithdrawalDecision.refused c).mpr ⟨a,t,op,fail,by rw [op];rfl⟩,fail,rfl⟩

end Program.BankWithdrawalSigned
