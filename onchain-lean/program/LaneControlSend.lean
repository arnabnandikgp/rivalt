import LaneControlInner

namespace Program.LaneControlSend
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

def Book (i : Nat) := i = 6

structure Prepared (s v w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (seeds b : Ptr) : Prop where
  pre : preflight p len xs s = .ok seeds v
  step : send p xs seeds v = invoke b (seeds+96) w
  packet : Packet v w (roles p xs) seeds b (message s p xs len)

variable (ctx : LaneControlAccess.Context s p len xs e)
include ctx

theorem prepare (high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (yes : preflight p len xs s = .ok seeds v) :
    ∃ b w, Prepared s v w p len xs seeds b := by
  obtain ⟨called,stage⟩ := LaneControlPrefix.staged ctx yes
  have input := BankLayout.instruction ctx.table.wire ctx.table.below
  have upper := stage.frame.level
  have room := ctx.room
  have window (i : Nat) (hi : i < 7) : AccWindow (accPtr p xs i) := by
    have n := ctx.count
    obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot ctx.table.wire
      (BankTable.member (i:=i) (by omega)) (ctx.table.original _ (by omega))
    exact AccWindow.of_inAccMem88
      ⟨Nat.le_trans (show STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat by decide) lo,by omega⟩
  have live : ∀ a ∈ views (roles p xs), AccWindow a := by
    intro a mem
    simp only [roles,views,List.mem_cons,List.not_mem_nil,or_false] at mem
    rcases mem with rfl|rfl|rfl
    · exact window 0 (by decide)
    · exact window 3 (by decide)
    · exact window 6 (by decide)
  obtain ⟨b,w,op,packet⟩ := LaneControlPacket.prepare (p:=p) (xs:=xs) seeds
    (OwnerScratch.keepInput input.2.1 input.1 (below stage.frame)) called.2.1
    (by have := input.1;unfold ix;omega) (by omega) (by omega) live
  exact ⟨b,w,yes,op,packet⟩

theorem frame (m : Prepared s v w p len xs seeds b) : Frame s w 1168 :=
  compose (LaneControlPrefix.staged ctx m.pre).2.frame m.packet.frame

omit ctx in
theorem call (ok : invoke b (seeds+96) w = .ok () u) :
    sysInvokeSignedC b (b+88) 3 (seeds+96) 1 w = .ok 0 u ∧
    u.stackSp = w.stackSp ∧ u.logs = w.logs ∧ u.cpiTrace.length = w.cpiTrace.length+1 := by
  simp only [invoke,bind_ok_iff,require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,_,step,rfl,rfl⟩ := ok
  have len : u.cpiTrace.length = w.cpiTrace.length+1 := by
    rw [(sysInvokeSignedC_cpiTrace_spec _ _ _ _ _ _ _ _ step).1 rfl]
    simp
  refine ⟨step,?_⟩
  unfold sysInvokeSignedC at step
  split at step
  · contradiction
  try dsimp only at step
  split at step
  · contradiction
  split at step
  · contradiction
  try dsimp only at step
  split at step
  · contradiction
  split at step
  · contradiction
  try dsimp only at step
  split at step
  · contradiction
  split at step
  · contradiction
  cases step
  exact ⟨rfl,rfl,len⟩

end Program.LaneControlSend
