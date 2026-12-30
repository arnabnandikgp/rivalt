import LaneEndBudgetFields

namespace Program.LaneEndLevel
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CollectLogLevel
variable {m p q v : Ptr}

theorem guardLevel (v : Bool) (c : Ptr) : Stable (SolanaM.require v c) := by
  intro s x t h
  cases v <;> cases h
  rfl

theorem sysLevel (p : Ptr) : Stable (getClock p) := by
  intro s x t h
  unfold getClock sysGetClock at h
  split at h
  · cases h;rfl
  split at h
  · contradiction
  cases h
  rfl

theorem clockLevel (h : getClockSlot s = .ok v t) : t.stackSp = s.stackSp-40 := by
  unfold getClockSlot at h
  obtain ⟨a,w,alloc,k⟩ := (bind_ok_iff ..).mp h
  have z : Stable (do
      let rc ← getClock a
      SolanaM.require (rc == 0) Err.unsupportedSysvar
      rawLoadU64 a) :=
    CollectLogLevel.bind (sysLevel a) fun _ =>
      CollectLogLevel.bind (guardLevel _ _) fun _ => by intro s x t h;cases h;rfl
  rw [z _ _ _ k]
  cases alloc
  rfl

theorem copyClock {a b n : Ptr} (cp : memcpy a b n s = .ok () t)
    (clk : getClockSlot t = .ok v u) : u.stackSp = s.stackSp-40 := by
  rw [clockLevel clk,CollectLogLevel.copy a b n _ _ _ cp]

theorem startLevel {a b c d : Ptr}
    (h : (do
      memcpy a b 32
      storeU64 c d (← getClockSlot)) s = .ok () t) : t.stackSp = s.stackSp-40 := by
  obtain ⟨_,_,cp,k⟩ := (bind_ok_iff ..).mp h
  obtain ⟨_,_,clk,w⟩ := (bind_ok_iff ..).mp k
  cases w
  have result := copyClock cp clk
  exact result

theorem beginLevel (h : OwnerEmit.beginEvent m q s = .ok () t) : t.stackSp = s.stackSp-40 := by
  unfold OwnerEmit.beginEvent at h
  obtain ⟨_,_,w,h⟩ := (bind_ok_iff ..).mp h
  cases w
  obtain ⟨_,_,w,h⟩ := (bind_ok_iff ..).mp h
  cases w
  obtain ⟨_,_,w,h⟩ := (bind_ok_iff ..).mp h
  cases w
  obtain ⟨_,_,w,h⟩ := (bind_ok_iff ..).mp h
  cases w
  have result := startLevel h
  exact result

theorem keys (q m p : Ptr) : Stable (OwnerEmit.identities q m p m 2) := by
  unfold OwnerEmit.identities
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  exact CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ =>
    CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => CollectLogLevel.copy _ _ _

theorem amounts (q m p n : Ptr) : Stable (OwnerEmit.amounts q m p m n 2) := by
  unfold OwnerEmit.amounts
  repeat' first
    | (intro s x t h; cases h; rfl)
    | (apply CollectLogLevel.bind; · intro s x t h; cases h; rfl)
    | intro _

theorem movement (h : Owner.emit m p m v 2 s = .ok () t) : t.stackSp = s.stackSp-240 := by
  rw [OwnerEmit.parts] at h
  obtain ⟨a,w,alloc,k⟩ := (bind_ok_iff ..).mp h
  obtain ⟨_,_,start,k⟩ := (bind_ok_iff ..).mp k
  obtain ⟨_,_,ids,last⟩ := (bind_ok_iff ..).mp k
  rw [amounts _ _ _ _ _ _ _ last,keys _ _ _ _ _ _ ids,beginLevel start]
  cases alloc
  change s.stackSp-200-40 = _
  simp only [UInt64.sub_eq_add_neg,UInt64.add_assoc]
  rw [show -(200:UInt64) + -40 = -240 by decide]

theorem silent {d : LaneEndFrame.Loc} {b : Ptr} {k : Bool} :
    Stable (LaneEndTransition.transition b d k) := by
  unfold LaneEndTransition.transition
  rw [LaneEndSteps.advance]
  unfold LaneEndPrincipal.move LaneEndSteps.budget LaneEndSteps.keepClaim LaneEndSteps.retire
    LaneEndSteps.revisions Owner.move Owner.bump
  repeat' first
    | exact guardLevel _ _
    | (refine CollectLogLevel.bind ?_ ?_)
    | (intro s x t h; cases h; rfl)
    | (split)
    | intro _

end Program.LaneEndLevel
