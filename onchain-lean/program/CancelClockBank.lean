import CancelClockService
import CancelLookupResult
import CancelPackedLookupResult
import CancelIsolatedIndex

namespace Program.CancelClockBank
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

/-- Values shared by the two forms after address checks and the clock
read. The cursor is taken from the serialized account boundary. No
condition is imposed on markers, ownership or keys in the suffix. -/
structure Fixed (s v : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : Nat) : Prop where
  gate : CancelDispatchResult.Ready s p xs len height e packed
  input : CancelGateInput.Input s p xs len e
  frame : Frame s v used
  cursor : AccountView.nextCursor (accPtr p xs 6) v = .ok (accPtr p xs 7) v
  remaining : (count xs).toNat = xs.length-7
  cap : (count xs).toNat ≤ 64
  signer : AccountImage.KeyAt v (keyPtr (accPtr p xs 0)) (rows s p xs).actor.account.key
  margin : BytesAt v (dataPtr (accPtr p xs 4)) (rows s p xs).ma.data
  address : AccountImage.KeyAt v (keyPtr (accPtr p xs 4)) (rows s p xs).ma.account.key
  record : BytesAt v (dataPtr (accPtr p xs 5)) (rows s p xs).exec.data
  size : (rows s p xs).ma.data.length = 1698
  width : (rows s p xs).exec.data.length = 124
  apart : (dataPtr (accPtr p xs 4)).toNat+1698 ≤ (dataPtr (accPtr p xs 5)).toNat
  sep : (dataPtr (accPtr p xs 5)).toNat+124 ≤ (dataPtr (accPtr p xs 6)).toNat
  above : v.stackSp.toNat ≤ (dataPtr (accPtr p xs 4)).toNat
  msg : BytesAt v (OwnerPair.message p xs) (BankWire.message s p xs len)
  revision : loadU64 (OwnerPair.message p xs) 8 v =
    .ok (CancelShape.revision (BankWire.message s p xs len)) v
  mode : loadU8 (dataPtr (accPtr p xs 4)) 78 v = .ok (byte (rows s p xs).ma 78) v

theorem fixed (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok packed t) (fr : Frame s v used) :
    Fixed s v p len height xs e packed used := by
  have ready := (CancelDispatchResult.checked h height packed).iff.mp ⟨t,gate⟩
  have input := CancelGateRaw.input h ready.2.1
  have im := CancelGateInput.images input
  have actor := CancelGateInput.slot input (i:=0) (by decide)
  have high := (CancelGateInput.slot input (i:=4) (by decide)).high
  have bound (i : Nat) (lt : i < 7) :=
    BankSpan.bounds h.bank.wire (BankTable.member (i:=i) (Nat.lt_of_lt_of_le lt input.many))
      (input.original i lt)
  have apart := (BankSpan.disjoint (bound 4 (by decide)) (bound 5 (by decide))).2
  rw [input.ma.width] at apart
  have sep := (BankSpan.disjoint (bound 5 (by decide)) (bound 6 (by decide))).2
  rw [input.exec.width] at sep
  obtain ⟨startIx,ix,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  have signed := OwnerScratch.keepInput ix startIx (below fr)
  have size := CancelIsolatedIndex.size h.bank input.many
  have cap := ready.2.2.2.2.1
  have ma := (after im.ma fr).bytes
  refine ⟨ready,input,fr,BankWithdrawalCursor.next h.bank fr (i:=6) input.many,
    size,by omega,(keyAfter actor.info.address fr).bytes.data,ma,
    (keyAfter im.ma.info.address fr).bytes.data,(after im.exec fr).bytes,
    im.maSize,im.execSize,apart,sep,?_,signed,CancelShape.readRevision signed ready.1,?_⟩
  · exact Nat.le_trans (by have := fr.level;omega) (Nat.le_trans h.bank.low high)
  · rw [loadU8_ok_iff]
    exact ⟨(AccountImage.asByte ma 78 (by rw [im.maSize];decide)).symm,rfl⟩

end Program.CancelClockBank
