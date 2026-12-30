import LaneStartQuiet
import LaneEndLevel

namespace Program.LaneStartLevel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLogLevel (Stable bind copy)

theorem fund (m p n : Ptr) : Stable (LaneStart.fund m p n) := by
  simp only [LaneStart.fund,Owner.move,Owner.bump,GovernRole.assoc]
  exact bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (LaneEndLevel.guardLevel _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (LaneEndLevel.guardLevel _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (LaneEndLevel.guardLevel _ _) fun _ =>
    by intro s x t h;cases h;rfl

theorem position (m k p : Ptr) (pb : UInt8) : Stable (LaneStart.positionData m k p pb) := by
  unfold LaneStart.positionData
  exact bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    by intro s x t h;cases h;rfl

theorem lane (r p l b a n : Ptr) (lb : UInt8) : Stable (LaneStart.laneData r p l b a n lb) := by
  unfold LaneStart.laneData
  exact bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (copy _ _ _) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    bind (by intro s x t h;cases h;rfl) fun _ =>
    by intro s x t h;cases h;rfl

end Program.LaneStartLevel
