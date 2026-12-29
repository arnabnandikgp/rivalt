import BankWithdrawalServices

namespace Program.BankWithdrawalReady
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
open BankWithdrawalServices BankWithdrawalLayout
variable (c : Services s p xs len e keys dir map) (busy : ¬ Clear (dataRows s p xs).m)
    (fit : 9 ≤ xs.length ∧ xs.length ≤ 73)
    (idle : BankWithdrawalStart.idle (dataRows s p xs).m)
    (pre : inspect (layout p xs len) s = .ok () t)
include c busy fit idle pre

theorem inputs :
    Occupied t (layout p xs len) (book s t p xs len e dir map) (UInt64.ofNat xs.length) ∧
    CollectPoolSweep.Buffers (zone (BankWithdrawalServices.table c) keys) t (layout p xs len)
      (book s t p xs len e dir map) ∧
    CollectPortfolioEnd.RowsReady t (layout p xs len) (book s t p xs len e dir map)
      (requestAt s p xs len) := by
  have occ := BankWithdrawalMaps.occupied c.toProfile c.witnesses fit c.clock c.time c.space
    pre idle busy c.headers (c.derive t pre)
  have facts := BankWithdrawalFacts.facts (BankWithdrawalServices.table c) c.toProfile fit.1
    c.space pre c.headers (c.derive t pre)
  exact ⟨occ,facts.buffers,SweepInitial.ready facts occ (admitted c fit.1 pre).2.2 (c.settle _ pre)⟩

theorem collected :
    (∃ u, portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t = .ok () u) ↔
    ∃ bal out, CollectPrepare.prepare (book s t p xs len e dir map)
      (requestAt s p xs len) = some (bal,out) := by
  obtain ⟨occ,_,ready⟩ := inputs c busy fit idle pre
  have eq := CollectPortfolioEnd.agrees occ (admitted c fit.1 pre).2.2 ready
  rw [show (requestAt s p xs len).amount = units s p xs len by rfl] at eq
  exact eq

theorem payment
    (op : portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t = .ok () u)
    (ok : CollectPrepare.prepare (book s t p xs len e dir map)
      (requestAt s p xs len) = some (bal,out)) :
    FundSpec.Spec u (scalar (layout p xs len) (units s p xs len) true)
      (∃ endBal, CashEntry.effects bal endBal (units s p xs len) true)
      (fun z => ∃ endBal, CashEntry.effects bal endBal (units s p xs len) true ∧
        WithdrawOutput.Effect (zone (BankWithdrawalServices.table c) keys) s z (layout p xs len)
          (dataRows s p xs) out (units s p xs len) endBal) := by
  obtain ⟨occ,buffers,ready⟩ := inputs c busy fit idle pre
  have sh := checked c.wire (by have := c.room;omega) fit.1 pre
  have im := linked c.toProfile fit.1 sh
  have ord := BankWithdrawalOrder.order (BankWithdrawalServices.table c) c.toProfile fit.1 sh
  have check := admission c.toProfile fit.1 sh
  have tokens := (check.iff.mp ⟨_,pre⟩).2.2.2.2.2.2.1
  have space := BankWithdrawalSpace.payout c.toProfile fit.1 c.space pre occ ready op
  have top := Nat.le_trans space.below (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  obtain ⟨_,auth,rules⟩ := admitted c fit.1 pre
  have st := WithdrawHandoff.state (ix := args s p xs len) im ord (check.frame _ pre) c.wire.low
    rfl occ buffers rules ready op ok top
  have spec := WithdrawHandoff.scalarSpec (ix := args s p xs len) st ord auth tokens space
    (c.transfer _ _ _ _ pre op ok)
  refine ⟨spec.complete,?_⟩
  intro z last
  obtain ⟨yes,endBal,done,effect⟩ := spec.committed last
  exact ⟨yes,endBal,done,WithdrawOutput.effect st ord im.ls top effect⟩

end Program.BankWithdrawalReady
