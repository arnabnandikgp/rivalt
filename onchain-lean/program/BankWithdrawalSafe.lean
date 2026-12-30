import BankWithdrawalBuffers

namespace Program.BankWithdrawalSafe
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
open WithdrawBuffers
variable {q : Ptr}
include tab

theorem safe (keys : Nat → Key) (lo : 9 ≤ xs.length) (hi : i < 9)
    (beginAt : (accPtr p xs i).toNat ≤ q.toNat)
    (endAt : q.toNat+m ≤ (accPtr p xs (i+1)).toNat)
    (noData : i = 2 ∨ i = 3 → q.toNat+m ≤ (AccountView.dataPtr (accPtr p xs i)).toNat) :
    Safe (zone tab keys) (layout p xs len) q m := by
  have low : 0x400000000 ≤ (accPtr p xs i).toNat := (BankTable.bound tab (i := i) (by omega)).base
  have top := (accPtr p xs (i+1)).toNat_lt
  refine ⟨by omega,?_⟩
  intro j ge lt
  have avoid (k n : Nat) (which : k = 2 ∨ k = 3) (small : n ≤ 10240) :
      ¬ inSpanNat (AccountView.dataPtr (accPtr p xs k)) n j := by
    unfold inSpanNat
    rcases Nat.lt_trichotomy i k with earlier|rfl|later
    · have next := BankRegion.order tab (i := i+1) earlier (by omega)
      have off := (BankTable.bound tab (i := k) (by omega)).data
      omega
    · have head := noData which
      omega
    · have bound := BankSetupSpace.boundary tab later (by omega) small
      change (AccountView.dataPtr (accPtr p xs k)).toNat+n ≤ _ at bound
      omega
  refine ⟨by omega,avoid 2 1698 (by decide) (by decide),?_,?_⟩
  · have outside : ¬ inSpanNat (lp (layout p xs len)) 76 j :=
      avoid 3 76 (by decide) (by decide)
    unfold CollectLedgerFrame.Outside
    unfold inSpanNat at outside
    omega
  · intro key size
    have base := (zone tab keys).low key (by omega)
    have order := BankRegion.order tab (i := i+1) hi lo
    change (accPtr p xs 9).toNat ≤ _ at base
    omega

theorem header (keys : Nat → Key) (lo : 9 ≤ xs.length) (hi : i < 9) :
    Safe (zone tab keys) (layout p xs len) (accPtr p xs i) 88 := by
  obtain ⟨_,_,d,stop⟩ := BankTable.bound tab (i := i) (by omega)
  exact safe tab keys lo hi (Nat.le_refl _) (by omega) (by intro;omega)

theorem body (keys : Nat → Key) (lo : 9 ≤ xs.length) (hi : i < 9)
    (other : i ≠ 2 ∧ i ≠ 3) (small : m ≤ 10240) :
    Safe (zone tab keys) (layout p xs len) (AccountView.dataPtr (accPtr p xs i)) m := by
  have d := (BankTable.bound tab (i := i) (by omega)).data
  have stop := BankSetupSpace.growth tab (i := i) (by omega)
  change (AccountView.dataPtr (accPtr p xs i)).toNat+10240 ≤ _ at stop
  exact safe tab keys lo hi (by omega) (by omega) (by omega)

end Program.BankWithdrawalSafe
