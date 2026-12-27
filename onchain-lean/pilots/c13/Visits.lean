import Before
import Pilot.Custody
import Pilot.EventCustody

/-! Stack and handler facts for the exact pilot functions. The log-bearing
collector can allocate at most one 264-byte record per visited slot. -/
set_option autoImplicit false
set_option maxRecDepth 8000
set_option maxHeartbeats 1800000
namespace Pilot.Visits
open LeanSVM Pilot.Before Pilot.Custody

local macro "walk_steps" : tactic =>
  `(tactic| repeat' first
    | simple_action
    | (refine zeroBind (by simple_action) fun _ => ?_)
    | split)

theorem recordStep (a b c d : Ptr) : Step 0 (record a b c d) := by
  unfold record check AccountView.dataLen loadU64 loadU8
  walk_steps

theorem stepStep (a : Ptr) : Step 0 (step a) := next a

theorem classicStep (a b c d : Ptr) : Step 0 (classic a b c d) := by
  unfold classic check AccountView.dataLen loadU64
  walk_steps

theorem keyStep (a b : Ptr) : Step 0 (copyKey a b) := by
  unfold copyKey
  walk_steps

theorem settleStep (a b c d e : Ptr) : Step 0 (settle a b c d e) := by
  unfold settle check loadU8 loadU16 loadU32 loadU64 storeU64
  repeat' first
    | simple_action
    | (refine zeroBind (by simple_action) fun _ => ?_)
    | (refine zeroBind (recordStep _ _ _ _) fun _ => ?_)
    | (refine zeroBind (stepStep _) fun _ => ?_)

theorem fourStep (a b c d e : Ptr) : Step 0 (four a b c d e) := by
  unfold four loadU64 storeU64
  repeat' first
    | simple_action
    | (refine zeroBind (by simple_action) fun _ => ?_)
    | (refine zeroBind (settleStep _ _ _ _ _) fun _ => ?_)
    | split

theorem collectStep (a b c d : Ptr) : Step 0 (collect a b c d) := by
  unfold collect
  repeat' refine zeroBind (fourStep _ _ _ _ _) fun _ => ?_
  exact read64 _

theorem logStep (a b c : Ptr) : Step 264 (Events.collection a b c) := by
  unfold Events.collection Events.send loadU32 loadU64 storeU8 storeU32 storeU64
  refine stepBind (alloc _) (by decide) fun _ => ?_
  walk_steps

theorem movementStep (a b c d e : Ptr) : Step 200 (Events.movement a b c d e) := by
  unfold Events.movement Events.send loadU8 loadU64 storeU8 storeU64
  refine stepBind (alloc _) (by decide) fun _ => ?_
  walk_steps

theorem er (a b c d : Ptr) : Step 0 (EventCustody.marketRecord a b c d) := recordStep a b c d
theorem es (a : Ptr) : Step 0 (EventCustody.step a) := stepStep a

theorem eventSettleStep (a b c d e : Ptr) : Step 264 (EventCustody.settle a b c d e) := by
  unfold EventCustody.settle EventCustody.check loadU8 loadU16 loadU32 loadU64 storeU64
  repeat' first
    | simple_action
    | (refine zeroBind (by simple_action) fun _ => ?_)
    | (with_reducible refine zeroBind (er _ _ _ _) fun _ => ?_)
    | (with_reducible refine zeroBind (es _) fun _ => ?_)
    | (with_reducible refine stepBind (logStep _ _ _) (by decide) fun _ => ?_)
    | split

theorem eventFourStep (a b c d e : Ptr) : Step 1056 (EventCustody.four a b c d e) := by
  unfold EventCustody.four loadU64 storeU64
  repeat' first
    | simple_action
    | (refine zeroBind (by simple_action) fun _ => ?_)
    | (refine stepBind (eventSettleStep _ _ _ _ _) (by decide) fun _ => ?_)
    | split

theorem eventCollectStep (a b c d : Ptr) : Step 4224 (EventCustody.collect a b c d) := by
  unfold EventCustody.collect
  repeat' refine stepBind (eventFourStep _ _ _ _ _) (by decide) fun _ => ?_
  exact read64 _

end Pilot.Visits
