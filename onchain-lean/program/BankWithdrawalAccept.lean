import BankWithdrawalTerms

namespace Program.BankWithdrawalAccept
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

theorem accepts (eligible : Eligible s p xs len e dir map bal out endBal) :
    ∃ post, CashSigned.entry p s = .ok () post ∧ BankWithdrawalTerms.Output c post out endBal := by
  obtain ⟨lo,hi,wide,sh,idle,wallet,vault,valid⟩ := eligible
  have im := linked c.toProfile lo sh
  have ord : CashProjection.Ordinary (dataRows s p xs) :=
    ⟨BankCashView.distinct c.toProfile lo sh,wallet,vault,im.l.dataAccount⟩
  have yes := (CashProjection.authorized e.runtime ord).mpr ⟨valid.1,valid.2.2.1⟩
  obtain ⟨t,pre⟩ := (admission c.toProfile lo sh).iff.mpr yes
  have prep := valid.2.1
  rw [← prepareEq (t := t)] at prep
  obtain ⟨u,op⟩ := (collected c busy ⟨lo,hi⟩ idle pre).mpr ⟨_,_,prep⟩
  have spec := payment c busy ⟨lo,hi⟩ idle pre op prep
  obtain ⟨z,last⟩ := spec.complete ⟨endBal,valid.2.2.2⟩
  obtain ⟨result,other,effect⟩ := (spec.committed last).2
  have eq : result = endBal := by
    have one := (WithdrawHost.outcome (slot := s.slot) (z := s.slot)).mpr ⟨valid.2.2.1,other,rfl⟩
    have two := (WithdrawHost.outcome (slot := s.slot) (z := s.slot)).mpr ⟨valid.2.2.1,valid.2.2.2,rfl⟩
    exact (Prod.mk.inj (Option.some.inj (one.symm.trans two))).1
  have view := BankWithdrawalRoute.margin c.toProfile lo pre
  have f := (admission c.toProfile lo sh).frame _ pre
  have scan := BankCashRemaining.result c.wire f lo view rfl (w := true) (fun _ => idle) c.witnesses.original
  rw [dite_eq_left (BankCashRemaining.original c.witnesses.original)] at scan
  refine ⟨z,?_,eq ▸ effect,WithdrawHost.output (b := book s s p xs len e dir map) (BankCashWire.request c.selector wide) busy rfl valid s.slot⟩
  rw [BankWithdrawalRoute.route c.toProfile ⟨lo,by omega⟩ wide pre,BankWithdrawalStart.run,
    SetupDispatch.advance _ scan,bind_ok_iff]
  exact ⟨(),u,op,last⟩

end Program.BankWithdrawalAccept
