import CancelCrossPostRow

namespace Program.CancelCrossPostFrame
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

open CancelCrossWire (marginImage stagedBytes stagedWidth)
open CancelSequenceWire (raised)
open CancelFinal (after)

/-- The intermediate state is fixed by the pre-state and operands.
The final trace is measured against the original pre-state. -/
structure Receipt (s t : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (p q : Ptr) (old : Raw)
    (revision held total : Ptr) (expired done : Bool) : Prop where
  accepted : allowed ma rec i held done
  cross : CancelCrossFrame.Effect s (written s m r i held total) m r i ma rec held total
  posted : CancelPosted.Posted (written s m r i held total) t p old revision total expired false
  margin : BytesAt t m (marginImage ma i held total)
  execution : BytesAt t r (raised rec.data 108)
  terminal : CancelFunds.active q t = .err 6025 t
  trace : traceOf t = traceOf (OwnerTriple.logged s
    [RestingPayload.payload (after old revision expired false).data (terms old) total])
  keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → CancelCrossFrame.Outside m r i z →
    CancelCrossPostRow.Outside q z → t.mem z = s.mem z

theorem earlier {x : Ptr} {xs : Bytes} (im : BytesAt u x xs)
    (above : u.stackSp.toNat ≤ x.toNat) (below : x.toNat+xs.length ≤ p.toNat)
    (out : CancelPosted.Posted u t p old revision total expired false) : BytesAt t x xs := by
  refine ⟨im.fits,?_⟩
  intro j hj
  have := im.fits
  have pos : (x+UInt64.ofNat j).toNat = x.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.receipt.kept _ (by omega) (by unfold inSpanNat;omega),im.data j hj]

variable (h : Input s m r i ma rec p q old)
include h

theorem widths (held total : Ptr) :
    (marginImage ma i held total).length = 1698 ∧ (raised rec.data 108).length = 124 := by
  have len := stagedWidth h.cross held total
  exact ⟨(length64 (stagedBytes ma i held total) 101 _ (by rw [len];decide)).trans len,
    (length64 rec.data 108 _ (by rw [h.cross.width];decide)).trans h.cross.width⟩

theorem receipt (ok : write m r (slot m i) p q revision held total expired done s = .ok () t) :
    Receipt s t m r i ma rec p q old revision held total expired done := by
  obtain ⟨yes,save⟩ := (CancelCrossPostResult.result h).mp ok
  have op : CancelCross.commit m r (slot m i) held total done s =
      .ok () (written s m r i held total) := (CancelCrossResult.result h.cross).mpr ⟨yes,rfl⟩
  obtain ⟨out,margin,execution⟩ := CancelCrossWire.receipt h.cross op
  have posted : CancelPosted.Posted (written s m r i held total) t p old revision total expired false := by
    obtain ⟨v,signal,posted⟩ := h.ready out revision expired
    rw [signal] at save
    cases save
    exact posted
  obtain ⟨len,width⟩ := widths h held total
  have sep := h.cross.apart
  have order := h.apart
  have bottom := h.above
  have low : (written s m r i held total).stackSp.toNat ≤ m.toNat := by
    rw [out.level];exact bottom
  refine ⟨yes,out,posted,earlier margin low (by omega) posted,
    earlier execution (by omega) (by omega) posted,?_,
    posted.receipt.trace.trans (OwnerEmit.loggedTrace _ out.trace),?_⟩
  · rw [h.offset,← posted.effect.offset]
    exact posted.terminal
  · intro z high away outside
    have same := CancelCrossPostRow.kept (h.preserved out) h.length h.codec
      (by rw [out.level];exact h.high) (by rw [out.level];exact h.room) h.offset save z
      (by rw [out.level];exact high) outside
    exact same.trans (out.keep z away)

end Program.CancelCrossPostFrame
