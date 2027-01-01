import CancelClockRoute
import PlacementDestination

namespace Program.CancelEntryBounds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {p len height tail out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat}

open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open CancelClockService (slot now Read)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelIsolatedIndex (count)

open CancelClockLookup (depth lookup number addr order Accepted)

theorem low (i : Nat) (hi : i < 7) (h : CancelGateInput.Input s p xs len e) :
    0x400000000 ≤ (dataPtr (accPtr p xs i)).toNat := by
  have b := BankSpan.bounds h.wire
    (BankTable.member (Nat.lt_of_lt_of_le hi h.many)) (h.original i hi)
  rw [b.data]
  exact Nat.le_trans b.base (Nat.le_add_right ..)

variable (got : CancelClockResult.Handoff s t u p len height tail xs e packed)
include got

theorem span :
    let a := addr p xs packed (number s p len xs packed)
    0x400000000 ≤ a.toNat ∧ a.toNat+390 ≤ (accPtr p xs 7).toNat := by
  have h := got.bank.input
  have lo := low 6 (by decide) h
  have endAt := (BankSpan.bounds h.wire (BankTable.member (i:=6) h.many)
    (h.original 6 (by decide))).limit
  have size : (rows s p xs).order.data.length = (BankTable.descriptor xs 6).dataLen.toNat :=
    BankTable.size
  rw [← size,show 6+1 = 7 by rfl] at endAt
  have ok := got.lookup.ready
  cases packed
  · have width : (rows s p xs).order.data.length = 390 := ok.1.1.2.2.2
    rw [width] at endAt
    exact ⟨lo,endAt⟩
  · have width : (rows s p xs).order.data.length = 6349 := ok.prepared.2.1.2.2.2
    rw [width] at endAt
    let id := number s p len xs true
    have fit := (accPtr p xs 7).toNat_lt
    have bound := PlacementDestination.bounded id
    have eq : id%16 = (id &&& 15) := by
      rw [← UInt64.toNat_inj,PlacementDestination.index]
      exact CancelPickRule.mod id
    have same : addr p xs true id = PlacementDestination.row (dataPtr (accPtr p xs 6)) id := by
      change dataPtr (accPtr p xs 6)+109+(id%16)*390 = dataPtr (accPtr p xs 6)+109+390*(id &&& 15)
      rw [eq,UInt64.mul_comm]
    dsimp only
    rw [same,PlacementDestination.rowNat (by omega)]
    omega

theorem balance : inputAddr tail 57 u = .ok tail u := by
  obtain ⟨lo,hi⟩ := span got
  have limit := (accPtr p xs 7).toNat_lt
  have room := IndividualRead.room got.lookup.codec
  rw [got.lookup.offset]
  apply inputAddr_ok
  · rw [atOffset,u64_add_ofNat_toNat_noWrap (by omega)]
    omega
  · rw [atOffset,u64_add_ofNat_toNat_noWrap (by omega)]
    change _ + 57 < 2^64
    omega

end Program.CancelEntryBounds
