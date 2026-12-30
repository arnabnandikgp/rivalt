import BankWithdrawalSpace

namespace Program.BankWithdrawalLookup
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

/- Trace an arbitrary lookup back to its signed descriptor. Missing
keys stay missing and do not impose a minimum number of witnesses. -/
theorem index (h : BankAlias.Canonical xs keys) (valid : Witness xs)
    (hit : RiskWire.lookup (tailRows s p xs) key = some a) :
    ∃ j, 9 ≤ j ∧ j < xs.length ∧ keys j = key ∧ BankTable.record s p xs j = a := by
  obtain ⟨mem,eq⟩ := RiskWire.lookup_bound hit
  obtain ⟨j,hj,rfl⟩ := List.mem_map.mp mem
  obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp hj
  simp only [Nat.one_mul] at eq ⊢
  have hi : 9+k < xs.length := by omega
  exact ⟨9+k,by omega,hi,(h.named _ hi (valid.original _ hi)).symm.trans eq,rfl⟩

def Width (xs : List SerializedAccSpec) (keys : Nat → Key) (key : Key) (n : Nat) :=
  ∀ j, 9 ≤ j → j < xs.length → keys j = key → (descriptor xs j).dataLen.toNat = n

theorem width (h : BankAlias.Canonical xs keys) (valid : Witness xs)
    (sz : Width xs keys key m) (hit : RiskWire.lookup (tailRows s p xs) key = some a) :
    a.data.length = m := by
  obtain ⟨j,lo,hi,same,rfl⟩ := index h valid hit
  exact BankTable.size.trans (sz _ lo hi same)

structure Header (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (addr : RiskWire.Keys) : Prop where
  state : Width xs keys addr.state 51
  risk : Width xs keys addr.risk 243
  flag : ∀ j, 9 ≤ j → j < xs.length → keys j = addr.risk →
    byte (BankTable.record s p xs j) 242 ≤ 1
  settlement : Width xs keys addr.settlement 88

end Program.BankWithdrawalLookup
