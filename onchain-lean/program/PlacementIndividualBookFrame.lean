import PlacementIndividualBookDecision

namespace Program.PlacementIndividualBookFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBook (Input parent)
open PlacementIndividualBookDecision (Admitted)
open PlaceStages (seq nonce)
open PlaceAdvance (Changed written)
open CollectSequence (bind)
open RestingSlot (bit)

variable {s u v t : SvmState} {m r p prev held total z : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw : Bytes}

def Outside (m r p z : Ptr) :=
  (z.toNat < p.toNat+84 ∨ p.toNat+96 ≤ z.toNat) ∧
  (z.toNat < m.toNat+91 ∨ m.toNat+99 ≤ z.toNat) ∧
  (z.toNat < m.toNat+101 ∨ m.toNat+109 ≤ z.toNat) ∧
  (z.toNat < r.toNat+108 ∨ r.toNat+124 ≤ z.toNat)

structure Result (s t : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (raw : Bytes)
    (prev held total : Ptr) (opening done : Bool) : Prop where
  allowed : Admitted ma rec raw prev held opening done
  balance : (t.readU64 (slot m i+84)).toNat + prev.toNat = Wire.read raw 84 8 + held.toNat
  count : (t.readU32 (slot m i+92)).toNat = Wire.read raw 92 4 + bit opening
  aggregate : t.readU64 (m+91) = total
  margin : (t.readU64 (m+101)).toNat = Wire.read ma.data 101 8 + 1
  execution : (t.readU64 (r+108)).toNat = Wire.read rec.data 108 8 + 1
  nonce : (t.readU64 (r+116)).toNat = Wire.read rec.data 116 8 + 1
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z, Outside m r (slot m i) z → t.mem z = s.mem z

variable (h : Input s m r i ma rec raw)
include h

theorem counters
    (step : PlacementSlot.change (slot m i) prev held total false opening s = .ok () u)
    (room : PlaceOutcome.Available ma.data rec.data) :
    ∃ v, PlacementPosting.book m r (slot m i) prev held total false opening true s =
        .ok () (v.writeU64 (m+91) total) ∧
      Changed u v m r (seq rec.data) (PlaceStages.parent (ma.data.take 150)) (nonce rec.data) ∧
      v.stackSp = u.stackSp := by
  have input := PlacementBooked.continued h.inputs h.layout step
  have ok := (PlaceOutcome.room input).mpr (by
    rw [PlaceOutcome.Available,parent];exact room)
  have fit := h.record.fits
  rw [h.width] at fit
  refine ⟨_,?_,PlaceAdvance.exactWrites ok input.apart fit,rfl⟩
  rw [PlacementPosting.book,bind step,bind (show PlaceExit.finish m r false true u =
    .ok () (written u m r (seq rec.data) (PlaceStages.parent (ma.data.take 150))
      (nonce rec.data)) by rw [PlaceStages.loads input];exact PlaceAdvance.advance ok)]
  rfl

theorem changed
    (step : PlacementSlot.change (slot m i) prev held total false opening s = .ok () u)
    (out : Changed u v m r (seq rec.data) (PlaceStages.parent (ma.data.take 150)) (nonce rec.data))
    (level : v.stackSp = u.stackSp)
    (ok : Admitted ma rec raw prev held opening done) :
    Result s (v.writeU64 (m+91) total) m r i ma rec raw prev held total opening done := by
  have lo := h.apart
  have endAt := h.record.fits
  rw [h.width] at endAt
  have atSlot := h.room.pos i (Nat.le_of_lt h.small)
  have a : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k:=91) (by omega)
  have b : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have c : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have d : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  have e : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by have := h.small;omega)
  have f : (slot m i+92).toNat = (slot m i).toNat+92 :=
    u64_add_ofNat_toNat_noWrap (k:=92) (by have := h.small;omega)
  have bound := h.small
  obtain ⟨sum,count,_,quiet,keep⟩ := PlacementSlotResult.stored h.layout.fits step
  have sp : u.stackSp = s.stackSp := by
    obtain ⟨_,_,_,rfl⟩ := PlacementSlotResult.result.mp step
    rfl
  have stable (j : Ptr) (ge : (slot m i).toNat ≤ j.toNat) (lt : j.toNat < r.toNat) :
      (v.writeU64 (m+91) total).mem j = u.mem j :=
    (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      (out.frame j (by omega) (by omega))
  obtain ⟨maSeq,recSeq,orderSeq⟩ := PlaceOutcome.reads h.inputs
  rw [parent] at maSeq
  refine ⟨ok,?_,?_,MemBytes.readU64_writeU64_self ..,?_,?_,?_,out.quiet.trans quiet,
    level.trans sp,?_⟩
  · rw [MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => stable j (by omega) (by omega)),
      sum,h.before]
  · rw [MemBytes.readU32_of_mem_eq (by omega) (fun j ge lt => stable j (by omega) (by omega)),
      count,h.count]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),out.margin,maSeq]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),out.execution,recSeq]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),out.order,orderSeq]
  · rintro j ⟨hslot,agg,margin,record⟩
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      out.frame j margin record,keep j hslot]

end Program.PlacementIndividualBookFrame
