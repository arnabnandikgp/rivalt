import BankWithdrawalDepth

namespace Program.BankWithdrawalSpace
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
open CollectBefore CollectPortfolioEnd BankWithdrawalBook

/- The first pass consumes 256 or 304 bytes per visited slot. Every
paid row costs another 368 bytes. Keep space for the actual signer. -/
def scratch : Nat := 424+1440+(304+368)*16+688

theorem payout (h : Profile s p xs len e.runtime keys true)
    (lo : 9 ≤ xs.length) (room : scratch ≤ s.stackSp.toNat)
    (pre : inspect (layout p xs len) s = .ok () t)
    (occ : Occupied t (layout p xs len) (book s t p xs len e dir map) (UInt64.ofNat xs.length))
    (ready : RowsReady t (layout p xs len) (book s t p xs len e dir map)
      (CashDecoded.input (dataRows s p xs) (args s p xs len) true))
    (op : CashRoute.portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t = .ok () u) :
    CashPay.Space u (layout p xs len) := by
  unfold scratch at room
  have sh := checked h.wire (by omega) lo pre
  have f := (admission h lo sh).frame _ pre
  have a := f.level
  have high := h.top
  have align := h.aligned
  have limit : positions (book s t p xs len e dir map) ≤ 16 := occ.inputs.cap
  obtain ⟨aligned,top,space⟩ := BankWithdrawalDepth.budget occ ready op
  unfold BankWithdrawalAlign.Aligned at aligned
  exact ⟨by omega,by omega,by omega,(BankCashOrder.space h lo sh).2.live⟩

end Program.BankWithdrawalSpace
