import BankWithdrawalFront

namespace Program.BankWithdrawalReadback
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

open BankWithdrawalMeta BankWithdrawalFrame BankWithdrawalBook
variable (c : Services s p xs len e keys dir map) (busy : ¬ Clear (dataRows s p xs).m)
include c busy

theorem readback (ok : CashSigned.entry p s = .ok () post)
    (eligible : Eligible s p xs len e dir map bal out endBal)
    (eff : BankWithdrawalTerms.Output c post out endBal) :
    BankRetain.Preserved (CollectTable.input s) post p xs len (BankWithdrawalFrame.writes xs) ∧
    records post p xs = (WithdrawHost.success (dataRows s p xs) out (units s p xs len) s.slot endBal).post := by
  obtain ⟨_,hi,_,_,t,u,⟨fit,_,pre⟩,op,_⟩ := BankWithdrawalLimit.occupied c.toProfile busy ok
  obtain ⟨lo,_,_,sh,idle,_,_,_,prep,_,_⟩ := eligible
  have tab := BankWithdrawalServices.table c
  have ord := BankWithdrawalOrder.order tab c.toProfile lo sh
  have frame := (admission c.toProfile lo sh).frame _ pre
  have im := linked c.toProfile lo sh
  obtain ⟨occ,buffers,ready⟩ := BankWithdrawalReady.inputs c busy ⟨lo,hi⟩ idle pre
  have top := Nat.le_trans (BankWithdrawalSpace.payout c.toProfile lo c.space pre occ ready op).below
    (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  have yes := (BankWithdrawalTerms.prepareEq (t := t)).trans prep
  have st := WithdrawHandoff.state (ix := args s p xs len) im ord frame c.wire.low
    rfl occ buffers (admitted c lo pre).2.2 ready op yes top
  obtain ⟨head,tail⟩ := BankWithdrawalMeta.prepare (e := e) (r := e.runtime) (dir := dir)
    (requestAt s p xs len) (dataRows s p xs).m (tailRows s p xs) prep
  refine ⟨preserved c lo sh eff.1,?_⟩
  rw [BankWithdrawalTable.full lo,BankWithdrawalFront.front c lo sh eff.1 st.size head]
  have endEq : tailRows post p xs = out.remaining :=
    BankWithdrawalTail.segmentRead tab c.canonical _ (Nat.le_refl _) (by omega)
      tail st.sizes eff.1.remaining
  rw [endEq]
  rfl

end Program.BankWithdrawalReadback
