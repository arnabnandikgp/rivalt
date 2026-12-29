import BankWithdrawalHeaders

namespace Program.BankWithdrawalFacts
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

theorem facts (h : Profile s p xs len e.runtime keys true) (lo : 9 ≤ xs.length)
    (space : BankWithdrawalSpace.scratch ≤ s.stackSp.toNat)
    (pre : inspect (layout p xs len) s = .ok () t)
    (hdr : BankWithdrawalMaps.Headers s p xs keys (book s t p xs len e dir map))
    (svc : BankWithdrawalMaps.Service t (layout p xs len) (book s t p xs len e dir map)) :
    SweepInitial.LayoutFacts (zone tab keys) t (layout p xs len) (book s t p xs len e dir map)
      (CashDecoded.input (dataRows s p xs) (args s p xs len) true) := by
  unfold BankWithdrawalSpace.scratch at space
  have sh := checked h.wire (by omega) lo pre
  have im := linked h lo sh
  have f := (admission h lo sh).frame _ pre
  have level := f.level
  have stable := BankWithdrawalSlot.stable h.wire f
  have margin := BankWithdrawalSlot.image h.wire (i := 2) (by omega) sh.margin.original
    (h.passive sh 2 (by decide))
  refine ⟨BankWithdrawalOrder.order tab h lo sh,BankWithdrawalBuffers.buffers tab h lo pre,
    ?_,?_,svc.directory,CollectProgress.held stable margin.info.address,?_,by omega⟩
  · intro tok entry
    have eq := (advance entry).symm.trans (BankWithdrawalCursor.next h.wire f (i := 8) (by omega))
    rw [(SvmStep.ok.inj eq).1]
    exact BankWithdrawalHeaders.safeList tab h.wire.room keys (i := 9) (m := xs.length-9)
      (by decide) (by omega)
  · intro i lt a mem eq
    change a ∈ tailRows s p xs at mem
    obtain ⟨j,hj,rfl⟩ := List.mem_map.mp mem
    obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp hj
    simp only [Nat.one_mul] at eq ⊢
    have hi : 9+k < xs.length := by omega
    have same : (BankTable.record s p xs (9+k)).account.key = keys (9+k) :=
      h.canonical.named _ hi (tab.original _ hi)
    exact BankTable.size.trans ((hdr i lt).settlement _ (by omega) hi (same.symm.trans eq))
  · have bytes := (after im.l f).bytes
    have sz := im.ls
    have active := OwnerRead.wordAt bytes 44 (by omega)
    have fees := OwnerRead.wordAt bytes 52 (by omega)
    have settled := OwnerRead.wordAt bytes 60 (by omega)
    exact ⟨congrArg UInt64.toNat active,fees,congrArg UInt64.toNat settled⟩

end Program.BankWithdrawalFacts
