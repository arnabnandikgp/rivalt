import CancelPriorSigned

namespace Program.CancelFinishInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CancelIsolatedResult (slot)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


def row (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  order s p xs packed (number s p len xs packed)
def address (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  addr p xs packed (number s p len xs packed)

structure Input (s : SvmState) (x m a q tail : Ptr) (actor : Key) (ma ip old : Raw) : Prop where
  signer : AccountImage.KeyAt s x actor
  margin : BytesAt s m ma.data
  marginSize : ma.data.length = 1698
  position : BytesAt s a ip.data
  size : ip.data.length = 157
  image : BytesAt s q old.data
  width : old.data.length = 390
  codec : Codec old
  offset : tail = atOffset q (terms old)

def Context (s z : SvmState) (p len tail : Ptr) (xs : List SerializedAccSpec) (packed : Bool) (i : Ptr) :=
  Input z (keyPtr (accPtr p xs 0)) (dataPtr (accPtr p xs 4)) (dataPtr (cursor p xs i))
    (address s p len xs packed) tail (rows s p xs).actor.account.key (rows s p xs).ma
    (position s p xs i) (row s p len xs packed)

/-- Close the stack frame even on an indexed prior visit. Its scratch
depth need not be fixed to transfer the signed account images. -/
theorem raised (alloc : Frame v w 424) (level : w.stackSp = ctx)
    (keep : PlacementTickWindow.Below w z ctx) :
    Frame v z (424+(w.stackSp.toNat-z.stackSp.toNat)) := by
  have hi := alloc.level
  have lo := keep.stack
  refine ⟨by omega,?_,keep.quiet.trans alloc.trace⟩
  intro j ge
  exact (keep.keep j (by rw [← level];omega)).trans (alloc.keep j ge)

variable (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
include got sel

theorem retained (fr : Frame v z n) : Context s z p len tail xs packed i := by
  have all := compose sel.frame fr
  have bank := got.fixed.bank
  have fixed := bank.input
  have images := CancelGateInput.images fixed
  have actor := (CancelGateInput.slot (i:=0) fixed (by decide)).info.address
  have full := compose bank.frame all
  have signed := (keyAfter actor full).bytes.data
  have low : 0x400000000 ≤ (address s p len xs packed).toNat := (CancelEntryBounds.span got.fixed).1
  have lev := bank.frame.level
  have start : s.stackSp.toNat ≤ 0x400000000 := fixed.low
  exact ⟨signed,(after images.ma full).bytes,images.maSize,
    (after sel.loaded.view fr).bytes,sel.loaded.header.2.2.2.1,
    OwnerScratch.keepInput got.fixed.lookup.image (by omega) (below all),
    got.fixed.lookup.length,got.fixed.lookup.codec,got.fixed.lookup.offset⟩

theorem result (room : 808 ≤ v.stackSp.toNat)
    (h : CancelGateRaw.Runtime s p xs len e) (suffix : Tail xs keys)
    (chosen : CancelIsolatedSelection.Chosen s p xs e i)
    (op : before p (base v) xs i (state v u p len xs i) = .ok () z) :
    Context s z p len tail xs packed i ∧
    (∃ n, Frame v z n) ∧ z.stackSp.toNat ≤ (base v).toNat := by
  obtain ⟨init,ptrs⟩ := CancelPriorBank.started got sel room
  have view := CancelPriorBank.view got sel room h suffix chosen
  have keep := (CancelPriorReceipt.unchanged (CancelPriorBank.bank got sel room) view op).2.1
  have fr := raised init ptrs.stack keep
  exact ⟨retained got sel fr,⟨_,fr⟩,keep.stack⟩

end Program.CancelFinishInput
