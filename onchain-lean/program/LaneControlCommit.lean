import LaneControlVerify

namespace Program.LaneControlCommit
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

def Writes (i : Nat) := i = 2 ∨ i = 6

structure Output (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  unchanged : BankRetain.Preserved s post p xs len Writes
  balances : MakerReadback.Balances s post p xs
  laneRow : row post p xs 2 = advance (row s p xs 2)
  bookRow : row post p xs 6 = publication s p len xs
  quiet : post.logs = s.logs
  calls : post.cpiTrace.length = s.cpiTrace.length+1

theorem width (sz : (row s p xs 2).data.length = 191) :
    (advance (row s p xs 2)).data.length = (descriptor xs 2).dataLen.toNat := by
  have a : 158+8 ≤ (row s p xs 2).data.length := by omega
  rw [advance,LaneEndField.len (by rw [LaneEndField.len a];omega),LaneEndField.len a,row,BankTable.size]

variable (ctx : LaneControlAccess.Context s p len xs e)
    (caller : request s p len xs e)
    (ret : Returned s u p len xs)
    (fr : Frame u v 16)
include ctx caller ret fr

theorem account : LaneEndFrame.At v (dataPtr (lane p xs)) 191 (row s p xs 2) := by
  have front := (LaneControlAccess.split ctx).mp caller
  have sz := (FirmPermit.sizes front.1.2.2.2).2
  exact ⟨(MakerHeader.later (LaneControlVerify.laneImage ctx ret) fr).bytes,sz⟩

theorem written (hit : LaneControl.advance (lane p xs) v = .ok () post) :
    room (row s p xs 2) ∧ Output s post p len xs := by
  have im := account ctx caller ret fr
  obtain ⟨room,store⟩ := LaneControlAdvance.success im hit
  have count := ctx.count
  have stack := ret.stack
  have n := width im.size
  have second : BankRegion.Only u post p xs MakerReadback.Writes := by
    intro j high away
    exact (store.frame j (by rw [n];exact away 2 (by omega) rfl)).trans (fr.keep _ high)
  have other := BankRetain.preserve (LaneControlVerify.table ctx ret) second
  have all : BankRegion.Only s post p xs Writes := by
    intro j high away
    exact (second j (by omega) (fun i idx yes => away i idx (.inl yes))).trans
      (ret.keep.outside j high (fun i idx yes => away i idx (.inr yes)))
  have full := BankRetain.preserve ctx.table all
  have same := BankWire.readback _ _ _ store.data
  rw [n] at same
  have tr := store.quiet.trans fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  refine ⟨room,full,?_,?_,?_,tr.2.2.1.trans ret.quiet,by rw [tr.2.2.2.1,ret.calls]⟩
  · intro i hi
    have orig := ctx.table.original i hi
    exact (BankOwnerNames.balance full.serialized (BankTable.member hi) orig).trans
      (BankOwnerNames.balance ctx.table.wire (BankTable.member hi) orig).symm
  · exact congrArg (fun bs => {row s p xs 2 with data := bs}) same
  · exact (other.sameRecord 6 (by omega) (by unfold MakerReadback.Writes;decide)).trans ret.image

end Program.LaneControlCommit
