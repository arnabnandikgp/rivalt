import CancelDistinctPrior

namespace Program.CancelDistinctStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open GovernInput (Frame compose)
variable {s t u v z bank : SvmState} {p len a : Ptr}
variable {xs : List SerializedAccSpec} {m n : Nat}
open CollectTable (input)
variable {i : Ptr}
open AccountView (dataPtr)
open CancelIsolatedPath (prior)
open CancelEntryReached (Reached)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (count cursor)
open PlacementContext (base)
open CancelPriorBank (state)
open CancelFinishInput (Context address)
variable {height tail : Ptr} {e : Governance.Env} {packed : Bool}
open GovernInput (after keyAfter)
variable {bs : Bytes}

theorem carry (first : Frame s t n) (last : Frame s z m)
    (im : BytesAt t a bs) (hi : s.stackSp.toNat ≤ a.toNat) : BytesAt z a bs := by
  refine ⟨im.fits,?_⟩
  intro j hj
  have fit := im.fits
  have above : s.stackSp.toNat ≤ (a+UInt64.ofNat j).toNat := by
    rw [u64_add_ofNat_toNat_noWrap (by omega)]
    omega
  rw [last.keep _ above,← first.keep _ above,im.data j hj]

variable (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
include got sel

theorem retained (full : Frame s z n) : Context s z p len tail xs packed i := by
  have head := got.fixed.bank
  have fixed := head.input
  have images := CancelGateInput.images fixed
  have actor := (CancelGateInput.slot (i:=0) fixed (by decide)).info.address
  have signed := (keyAfter actor full).bytes.data
  have low : 0x400000000 ≤ (address s p len xs packed).toNat := (CancelEntryBounds.span got.fixed).1
  have start : s.stackSp.toNat ≤ 0x400000000 := fixed.low
  have span := BankSpan.bounds fixed.wire (BankTable.member sel.hit.1) sel.hit.2.1
  have high : s.stackSp.toNat ≤ (dataPtr (cursor p xs i)).toNat := by
    rw [cursor,span.data]
    exact Nat.le_trans (Nat.le_trans start span.base) (Nat.le_add_right ..)
  exact ⟨signed,(after images.ma full).bytes,images.maSize,
    carry (compose head.frame sel.frame) full sel.loaded.view.bytes high,sel.loaded.header.2.2.2.1,
    carry head.frame full got.fixed.lookup.image (Nat.le_trans start low),
    got.fixed.lookup.length,got.fixed.lookup.codec,got.fixed.lookup.offset⟩

theorem started (room : 808 ≤ v.stackSp.toNat) :
    ∃ n, Window s (state v u p len xs i) p xs len (base v) n ∧
      (base v).toNat+424 ≤ s.stackSp.toNat := by
  obtain ⟨start,ptrs⟩ := CancelPriorBank.started got sel room
  have prior := compose got.fixed.bank.frame sel.frame
  have lift := prior.level
  have span : (base v).toNat+424 = v.stackSp.toNat := start.level
  have fixed := got.fixed.bank.input
  have free := fixed.room
  have cap := got.fixed.bank.cap
  have size := got.fixed.bank.remaining
  have ok : xs.length ≤ 71 := by omega
  have mark := CancelAliasMask.add (CancelAliasMask.empty xs) sel.hit ok
  refine ⟨_,⟨⟨⟨fixed.wire,fixed.low,by omega⟩,compose prior start,fixed.many,ok,
    ptrs.count,ptrs.start,by omega,?_⟩,Nat.le_refl _,by omega⟩,by omega⟩
  rw [ptrs.used]
  simpa using mark

end Program.CancelDistinctStart
