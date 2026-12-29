import BankWithdrawalMaps
import SweepInitial

namespace Program.BankWithdrawalHeaders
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
open BankWithdrawalIndex BankWithdrawalLayout WithdrawBuffers
variable (tab : BankTable.Table s p xs len)

include tab

theorem protectedHeader (keys : Nat → Key) (lo : 9 ≤ i) (hi : i < xs.length) :
    Safe (zone tab keys) (layout p xs len) (accPtr p xs i) 88 := by
  have bounds := BankTable.bound tab hi
  have low : 0x400000000 ≤ (accPtr p xs i).toNat := bounds.base
  have limit := bounds.limit
  have head := bounds.data
  have upper := (accPtr p xs (i+1)).toNat_lt
  have margin : (mp (layout p xs len)).toNat + 1698 ≤ (accPtr p xs i).toNat :=
    BankSetupSpace.boundary tab (i := 2) (by omega) hi (by decide)
  have ledger : (lp (layout p xs len)).toNat + 76 ≤ (accPtr p xs i).toNat :=
    BankSetupSpace.boundary tab (i := 3) (by omega) hi (by decide)
  refine ⟨by omega,?_⟩
  intro j ge lt
  refine ⟨by omega,by unfold inSpanNat;omega,by unfold CollectLedgerFrame.Outside;omega,?_⟩
  intro k size
  change extent xs keys k = 88 at size
  obtain ⟨idx,hit,_,ok,_⟩ := assigned (show 0 < extent xs keys k by omega)
  change j.toNat < (ptr p xs keys k).toNat+48 ∨ (ptr p xs keys k).toNat+88 ≤ j.toNat
  simp only [BankWithdrawalIndex.ptr,hit]
  have data := (BankTable.bound tab ok).data
  by_cases le : i ≤ idx
  · have before := BankRegion.order tab le (Nat.le_of_lt ok)
    left;omega
  · have endAt := BankSetupSpace.boundary tab (i := idx) (by omega) hi (by decide : 88 ≤ 10240)
    change (AccountView.dataPtr (accPtr p xs idx)).toNat+88 ≤ _ at endAt
    right;omega

theorem safeList (room : 248 ≤ s.stackSp.toNat) (keys : Nat → Key)
    (lo : 9 ≤ i) (hi : i+m ≤ xs.length) :
    SweepHeaders.SafeList (zone tab keys) (layout p xs len) (accPtr p xs i) (segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have wire : BankObserved.Input s p xs len := ⟨tab.wire,tab.below,room⟩
    rw [segment,List.range'_succ,List.map_cons,SweepHeaders.SafeList,
      BankWithdrawalSlot.following wire idx (tab.original _ idx) (initial s)]
    exact ⟨protectedHeader tab keys lo idx,ih (by omega) (by omega)⟩

end Program.BankWithdrawalHeaders
