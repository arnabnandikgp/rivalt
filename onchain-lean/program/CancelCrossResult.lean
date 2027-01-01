import CancelCrossStage

namespace Program.CancelCrossResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CancelCrossInput (Input reserved orders)
open PlacementMarketMove (slot)
open CancelCrossStage (stage staged)
open CollectSequence (bind refused)
variable {s t : SvmState} {m r p held total code : Ptr} {ma rec : Raw} {i : Nat} {done : Bool}

def allowed (ma rec : Raw) (i : Nat) (held : Ptr) (done : Bool) :=
  (held.toNat ≤ reserved ma i ∧ 0 < orders ma i) ∧ CancelSequenceWire.accept ma.data rec.data done

def written (s : SvmState) (m r : Ptr) (i : Nat) (held total : Ptr) :=
  CancelSequenceResult.written (stage s m i held total) m r

theorem complete (ok : CancelCross.commit m r p held total done s = .ok () t) : done = true := by
  obtain ⟨⟨⟩,_,_,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨⟨⟩,_,_,step⟩ := (bind_ok_iff ..).mp rest
  exact CancelSequenceResult.complete step

variable (h : Input s m r i ma rec)
include h

theorem after (yes : held.toNat ≤ reserved ma i ∧ 0 < orders ma i) (total : Ptr) (done : Bool) :
    CancelCross.commit m r (slot m i) held total done s =
      CancelSequence.advance m r done (stage s m i held total) := by
  have op : CancelSlot.change (slot m i) held s = .ok () (CancelSlotResult.written s (slot m i) held) :=
    (CancelSlotWire.result h.selected h.len).mpr ⟨yes,rfl⟩
  rw [CancelCross.commit,bind op,bind (show storeU64 m 91 total
    (CancelSlotResult.written s (slot m i) held) = .ok () (stage s m i held total) by rfl)]

theorem run (held total : Ptr) (done : Bool) :
    CancelCross.commit m r (slot m i) held total done s =
      if held.toNat ≤ reserved ma i then
        if 0 < orders ma i then
          if done then
            if Wire.read rec.data 108 8+1 < 2^64 then
              if Wire.read ma.data 101 8+1 < 2^64 then .ok () (written s m r i held total)
              else .err 6010 (CancelSequenceResult.first (stage s m i held total) r)
            else .err 6010 (stage s m i held total)
          else .err 6028 (stage s m i held total)
        else .err 6010 s
      else .err 6013 s := by
  split
  · next le =>
    split
    · next pos =>
      have out := staged h ⟨le,pos⟩ total
      rw [after h ⟨le,pos⟩,CancelSequenceResult.run (by have := h.apart;omega) h.fit,
        out.execution,out.parent]
      rfl
    · next empty =>
      have err : CancelSlot.change (slot m i) held s = .err 6010 s :=
        (CancelSlotWire.refusal h.selected h.len).mpr ⟨.inr ⟨le,Nat.eq_zero_of_not_pos empty,rfl⟩,rfl⟩
      rw [CancelCross.commit,refused err]
  · next no =>
    have err : CancelSlot.change (slot m i) held s = .err 6013 s :=
      (CancelSlotWire.refusal h.selected h.len).mpr ⟨.inl ⟨Nat.lt_of_not_ge no,rfl⟩,rfl⟩
    rw [CancelCross.commit,refused err]

theorem result :
    CancelCross.commit m r (slot m i) held total done s = .ok () t ↔
      allowed ma rec i held done ∧ t = written s m r i held total := by
  rw [run h,allowed,CancelSequenceWire.accept]
  grind

theorem admitted :
    (∃ t, CancelCross.commit m r (slot m i) held total done s = .ok () t) ↔
      allowed ma rec i held done := by
  simp [result h]

/-- The early slot checks outrank incomplete coverage, and both counter
overflows follow that coverage check. The exact provisional state is in run. -/
theorem rollback (err : CancelCross.commit m r (slot m i) held total done s = .err code t)
    (original : SvmState) :
    ¬ allowed ma rec i held done ∧
    code = (if held.toNat ≤ reserved ma i then
              if 0 < orders ma i then if done then 6010 else 6028 else 6010
            else 6013) ∧
    OwnerReceipt.visible original (CancelCross.commit m r (slot m i) held total done s) =
      original ∧ traceOf t = traceOf s ∧ t.stackSp = s.stackSp := by
  have no : ¬ allowed ma rec i held done := by
    intro yes
    obtain ⟨v,ok⟩ := (admitted (total:=total) h).mpr yes
    rw [err] at ok
    contradiction
  refine ⟨no,?_⟩
  rw [err]
  rw [run h] at err
  split at err
  · next le =>
    rw [ite_eq_left le]
    split at err
    · next pos =>
      rw [ite_eq_left pos]
      split at err
      · next cover =>
        rw [ite_eq_left cover]
        split at err
        · split at err
          · contradiction
          · cases err;exact ⟨rfl,rfl,rfl,rfl⟩
        · cases err;exact ⟨rfl,rfl,rfl,rfl⟩
      · next bad =>
        rw [ite_eq_right bad]
        cases err;exact ⟨rfl,rfl,rfl,rfl⟩
    · next empty =>
      rw [ite_eq_right empty]
      cases err;exact ⟨rfl,rfl,rfl,rfl⟩
  · next low =>
    rw [ite_eq_right low]
    cases err;exact ⟨rfl,rfl,rfl,rfl⟩

end Program.CancelCrossResult
