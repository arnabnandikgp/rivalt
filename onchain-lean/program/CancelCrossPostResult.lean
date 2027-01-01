import CancelCrossPostInput

namespace Program.CancelCrossPostResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossResult (allowed written)
variable {s t u : SvmState} {m r p q held total revision code : Ptr}
    {ma rec old : Raw} {i : Nat} {expired done : Bool}
open CancelCrossPostInput (Input)
open CancelCrossPost (write)
open CancelSave (signal)
open CollectSequence (bind refused)

theorem complete {x : Ptr} (ok : write m r x p q revision held total expired done s = .ok () t) :
    done = true := by
  obtain ⟨⟨⟩,_,prior,_⟩ := (bind_ok_iff ..).mp ok
  exact CancelCrossResult.complete prior

variable (h : Input s m r i ma rec p q old)
include h

theorem result :
    write m r (slot m i) p q revision held total expired done s = .ok () t ↔
      allowed ma rec i held done ∧
      signal p q revision total expired false (written s m r i held total) = .ok () t := by
  constructor
  · intro ok
    obtain ⟨⟨⟩,_,op,save⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨yes,rfl⟩ := (CancelCrossResult.result h.cross).mp op
    exact ⟨yes,save⟩
  · rintro ⟨yes,save⟩
    exact (bind_ok_iff ..).mpr ⟨(),_,(CancelCrossResult.result h.cross).mpr ⟨yes,rfl⟩,save⟩

theorem admitted :
    (∃ t, write m r (slot m i) p q revision held total expired done s = .ok () t) ↔
      allowed ma rec i held done := by
  constructor
  · rintro ⟨t,ok⟩
    exact ((result h).mp ok).1
  · intro yes
    obtain ⟨u,op⟩ := (CancelCrossResult.admitted (total:=total) h.cross).mpr yes
    obtain ⟨t,save,_⟩ := h.ready (CancelCrossFrame.stored h.cross op) revision expired
    exact ⟨t,(bind_ok_iff ..).mpr ⟨(),u,op,save⟩⟩

theorem refusal :
    write m r (slot m i) p q revision held total expired done s = .err code t ↔
      CancelCross.commit m r (slot m i) held total done s = .err code t := by
  rw [write]
  constructor
  · intro err
    cases op : CancelCross.commit m r (slot m i) held total done s with
    | ok x u =>
      cases x
      obtain ⟨v,save,_⟩ := h.ready (CancelCrossFrame.stored h.cross op) revision expired
      rw [bind op,save] at err
      contradiction
    | err c u =>
      rw [refused op] at err
      exact err
  · intro err
    rw [refused err]

theorem rollback (err : write m r (slot m i) p q revision held total expired done s = .err code t)
    (original : SvmState) :
    ¬ allowed ma rec i held done ∧
    OwnerReceipt.visible original (write m r (slot m i) p q revision held total expired done s) =
      original ∧ traceOf t = traceOf s ∧ t.stackSp = s.stackSp := by
  obtain ⟨no,_,_,trace,level⟩ := CancelCrossResult.rollback h.cross ((refusal h).mp err) original
  exact ⟨no,by rw [err];rfl,trace,level⟩

end Program.CancelCrossPostResult
