import BankWithdrawalSafe

namespace Program.BankWithdrawalOrder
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
include tab

theorem program (keys : Nat → Key) (lo : 9 ≤ xs.length) :
    Safe (zone tab keys) (layout p xs len) (OwnerPair.program p xs len) 32 := by
  have high := tab.wire.noWrap
  have low : 0x400000000 ≤ p.toNat := tab.wire.aboveAccLo
  have last : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    tab.wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have pid : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  refine ⟨by omega,?_⟩
  intro j ge lt
  have m : (mp (layout p xs len)).toNat+1698 ≤ (OwnerPair.message p xs).toNat :=
    BankSetupSpace.message tab (i := 2) (by omega) (by decide)
  have l : (lp (layout p xs len)).toNat+76 ≤ (OwnerPair.message p xs).toNat :=
    BankSetupSpace.message tab (i := 3) (by omega) (by decide)
  refine ⟨by omega,by unfold inSpanNat;omega,by unfold CollectLedgerFrame.Outside;omega,?_⟩
  intro k size
  change extent xs keys k = 88 at size
  obtain ⟨i,hit,_,hi,_⟩ := assigned (show 0 < extent xs keys k by omega)
  right
  change (ptr p xs keys k).toNat+88 ≤ j.toNat
  simp only [ptr,hit]
  exact Nat.le_trans (BankSetupSpace.message tab hi (by decide : 88 ≤ 10240)) (by omega)

theorem order (h : Profile s p xs len r keys true) (lo : 9 ≤ xs.length)
    (sh : Shape xs (receiver s p xs len)) : WithdrawBuffers.Order (zone tab keys) (layout p xs len) := by
  have bound := BankRegion.ends tab (i := 7) (j := 9) (by omega) (by decide) lo
  rw [sh.token.wallet.size] at bound
  refine ⟨BankCashOrder.order h lo sh,?_,program tab keys lo,
    BankWithdrawalSafe.body tab keys lo (i := 1) (by decide) (by decide) (by decide),
    BankWithdrawalSafe.body tab keys lo (i := 4) (by decide) (by decide) (by decide),
    BankWithdrawalSafe.body tab keys lo (i := 6) (by decide) (by decide) (by decide),
    BankWithdrawalSafe.body tab keys lo (i := 7) (by decide) (by decide) (by decide),
    bound⟩
  simp only [List.mem_cons,List.not_mem_nil,or_false,CashRoute.slots]
  rintro a (rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl) <;>
    exact BankWithdrawalSafe.header tab keys lo (by decide)

end Program.BankWithdrawalOrder
