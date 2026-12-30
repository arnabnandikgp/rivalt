import LaneCashBodyResult
import BankWithdrawalBuffers

namespace Program.LaneCashZone
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open AccountView (dataPtr)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open BankWithdrawalIndex (assigned ptr extent)
open LaneCashWindow (Window)
open LaneCashMapped (Ledgers)
variable {s : SvmState} {b j : Ptr} {a : Accounts} {e : Env} {pos : Ptr} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i : Nat} {k : Key}

variable (tab : BankTable.Table s p xs len)
include tab

theorem ledgers (keys : Nat → Key) : Ledgers (zone tab keys) := by
  intro k j size live ne
  change extent xs keys k = 76 at size
  obtain ⟨i,eq,_,hi,a⟩ := assigned (show 0 < extent xs keys k by omega)
  obtain ⟨l,hit,_,hl,b⟩ := assigned live
  simp only [extent,eq] at size
  simp only [zone,ptr,eq,hit,extent]
  rcases Nat.lt_trichotomy i l with lt|lt|lt
  · have f := BankRegion.ends tab hi lt (Nat.le_of_lt hl)
    change (dataPtr (accPtr p xs i)).toNat+_ ≤ _ at f
    have e := (BankTable.bound tab hl).data
    omega
  · subst l
    exact (ne (b.symm.trans a)).elim
  · have f := BankRegion.ends tab hl lt (Nat.le_of_lt hi)
    change (dataPtr (accPtr p xs l)).toNat+_ ≤ _ at f
    have e := (BankTable.bound tab hi).data
    omega

theorem window (canon : BankAlias.Canonical xs keys) :
    Window (zone tab keys) (tailRows s p xs) := by
  intro w mem
  obtain ⟨i,idx,rfl⟩ := List.mem_map.mp mem
  have bounds : 9 ≤ i ∧ i < xs.length := by
    obtain ⟨k,lt,same⟩ := List.mem_range'.mp idx
    simp only [Nat.one_mul] at same
    omega
  rw [(BankWithdrawalLayout.identity tab canon bounds.1 bounds.2).1]
  have ge := BankRegion.order tab bounds.1 (Nat.le_of_lt bounds.2)
  have off := (BankTable.bound tab bounds.2).data
  refine ⟨by unfold zone;dsimp only;omega,?_⟩
  intro k size
  change extent xs keys k = 76 ∨ extent xs keys k = 88 at size
  obtain ⟨j,eq,_,hj,_⟩ := assigned (show 0 < extent xs keys k by omega)
  simp only [zone,ptr,extent,eq]
  have pos := (BankTable.bound tab hj).data
  by_cases before : j < i
  · have f := BankRegion.ends tab hj before (Nat.le_of_lt bounds.2)
    change (dataPtr (accPtr p xs j)).toNat+_ ≤ _ at f
    omega
  · have after := BankRegion.order tab (Nat.le_of_not_gt before) (Nat.le_of_lt hj)
    omega

end Program.LaneCashZone
