import LaneControlBridge

namespace Program.LaneControlVerify
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}
open LaneControlAccess (request)
open LaneControlRule (target attempt)
open LaneControlDecision (Callee Last)
open LaneControlWire (payload)
open MakerManageRule (changed configured)
open LaneControlInner (allowed updated event)
open LaneControlPrefix (Staged preflight finish)
open LaneControlPacket (Packet roles)
open LaneControlTable (invoke views)
open CpiInvokeAuto
variable {seeds b : Ptr}
open LaneControlInner (execute Serialization)
open LaneControlSend (Prepared Book)
variable {a : LaneControlInner.Input} {inner : SvmState}
open LaneControlBridge (Returned publication Event)
open LaneControlDepth (room advance)
open LaneControlFront (image)
open AccountView (dataPtr)

def Match (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  LaneControlBook.linked (row s p xs 1) (row s p xs 2) (target (row s p xs 6))

theorem view (tab : BankTable.Table u p xs len) (n : xs.length = 7) :
    LaneStartPublished.Image u (book p xs) (row u p xs 6) := by
  have hit : 6 < xs.length := by omega
  have atBook := BankTable.slot tab hit
  obtain ⟨_,lo,_,_,limit⟩ := BankLayout.slot tab.wire (BankTable.member hit) (tab.original _ hit)
  have off : (book p xs + ABI.accIsExecutableOffset).toNat = (book p xs).toNat+3 := by
    exact u64_add_ofNat_toNat_noWrap (k:=3) (by unfold book;omega)
  exact ⟨image tab n 6 (by decide),atBook.writable,atBook.executable,atBook.flag,
    by rw [off];exact Nat.le_trans tab.below (Nat.le_trans lo (Nat.le_add_right _ _))⟩

variable (ctx : LaneControlAccess.Context s p len xs e)
    (caller : request s p len xs e) (good : allowed s p len xs e)
    (ret : Returned s u p len xs)
include ctx ret

theorem table : BankTable.Table u p xs len :=
  ⟨ret.keep.serialized,Nat.le_trans (by have := ret.stack;omega) ctx.table.below,ctx.table.original⟩

theorem laneImage :
    MakerHeader.Image u (lane p xs) (row s p xs 2) := by
  have im := image (table ctx ret) ctx.count 2 (by decide)
  rw [row,ret.keep.sameRecord 2 (by have := ctx.count;omega)
    (by unfold LaneControlSend.Book;decide)] at im
  exact im

include caller good

theorem spec : Spec u (verify p xs u) 16 (Match s p xs) := by
  have size := ctx.count
  have tab := table ctx ret
  have pub := view tab size
  rw [ret.image] at pub
  have regIm := image tab size 1 (by decide)
  rw [row,ret.keep.sameRecord 1 (by omega) (by unfold LaneControlSend.Book;decide)] at regIm
  have front := (LaneControlAccess.split ctx).mp caller
  obtain ⟨rs,ls⟩ := FirmPermit.sizes front.1.2.2.2
  obtain ⟨after,bytes,_⟩ := BankLayout.instruction tab.wire tab.below
  rw [ret.keep.instruction] at bytes
  have wide := caller.2.1
  have min := MakerManageRule.size good.1
  have out := MakerManageFields.fields min (Nat.le_of_eq (LaneControlWire.map wide).length.symm)
  have full : 619 ≤ (publication s p len xs).data.length := out.size.symm ▸ min
  have stack := ret.stack
  have low := ctx.room
  have aligned := ctx.align
  apply GovernCheck.change (LaneControlTerms.readback regIm (laneImage ctx ret) pub
    bytes rs ls full wide after (by omega) (by omega))
  exact LaneControlBook.readback (reg:=row s p xs 1) (lane:=row s p xs 2) wide min good.2

end Program.LaneControlVerify
