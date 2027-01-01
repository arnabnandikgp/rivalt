import PlacementIndividualSetup

namespace Program.PlacementIndividualAliasLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementMarketMove (Room)
open PlacementSeekMask (Original)

/-! Only the first ten serialized accounts are needed to locate the
instruction reads. Do not use a full table to bound these intervals. -/
variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
include h ready

theorem bound {i : Nat} (hi : i < 10) :
    BankSpan.Bounds (accPtr p xs i) (accPtr p xs (i+1)) (BankTable.descriptor xs i).dataLen.toNat :=
  BankSpan.bounds h.bank.wire (BankTable.member (Nat.lt_of_lt_of_le hi ready.1.1))
    ((PlacementRawEntry.input h ready.1).original _ hi)

theorem order {i j : Nat} (le : i ≤ j) (hi : j ≤ 10) :
    (accPtr p xs i).toNat ≤ (accPtr p xs j).toNat := by
  induction le with
  | refl => exact Nat.le_refl _
  | @step j _ ih =>
    have b := bound h ready (i:=j) hi
    have := b.limit
    rw [b.data] at this
    exact Nat.le_trans (ih (by omega)) (Nat.le_trans (by omega) this)

theorem ends {i j : Nat} (lt : i < j) (hi : j ≤ 10) :
    (dataPtr (accPtr p xs i)).toNat+(BankTable.descriptor xs i).dataLen.toNat ≤
      (accPtr p xs j).toNat :=
  Nat.le_trans (bound h ready (i:=i) (by omega)).limit (order h ready lt hi)

theorem room : Room (dataPtr (accPtr p xs 7)) := by
  have fixed := PlacementRawEntry.input h ready.1
  have lim := (bound h ready (i:=7) (by decide)).limit
  rw [fixed.ma.width] at lim
  exact ⟨(PlacementBankInput.slot fixed (i:=7) (by decide)).high,
    by have := (accPtr p xs (7+1)).toNat_lt;omega⟩

theorem layout (ctx : Ptr) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :
    Located s p len ctx xs e dir map := by
  have input := PlacementRawEntry.input h ready.1
  have md := (bound h ready (i:=7) (by decide)).data
  have early (i : Nat) (lt : i < 7) :
      0x400000000 ≤ (dataPtr (accPtr p xs i)).toNat ∧
      (dataPtr (accPtr p xs i)).toNat + (BankTable.record s p xs i).data.length ≤
        (dataPtr (accPtr p xs 7)).toNat := by
    have stop := ends h ready lt (by decide)
    rw [BankTable.size]
    exact ⟨(PlacementBankInput.slot input (i:=i) (by omega)).high,Nat.le_trans stop (by omega)⟩
  have later (i : Nat) (lt : 7 < i) (hi : i < 10) :
      (dataPtr (accPtr p xs 7)).toNat+1698 ≤ (dataPtr (accPtr p xs i)).toNat := by
    have stop := ends h ready lt (by omega)
    rw [input.ma.width] at stop
    exact Nat.le_trans stop (by rw [(bound h ready hi).data];omega)
  refine ⟨?_,early 2 (by decide),early 3 (by decide),early 5 (by decide),
    later 8 (by decide) (by omega),later 9 (by decide) (by omega),?_⟩
  have first := bound h ready (i:=0) (by omega)
  have ge : 0x400000000 ≤ (accPtr p xs 0).toNat := first.base
  have left := (early 0 (by decide)).2
  change 0x400000000 ≤ (keyPtr (accPtr p xs 0)).toNat ∧
    (keyPtr (accPtr p xs 0)).toNat+32 ≤ (dataPtr (accPtr p xs 7)).toNat
  rw [first.key]
  rw [first.data] at left
  omega
  rw [← input.ma.width]
  exact (BankSlot.setup h.bank.wire h.bank.low (BankTable.member input.ma.index)
    (input.original 7 (by decide))).2

end Program.PlacementIndividualAliasLayout
