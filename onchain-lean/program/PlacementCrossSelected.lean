import PlacementCrossResult

namespace Program.PlacementCrossSelected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrepare (Input)
open PlacementCrossResult (Output)
open PlacementMarketMove (Room slot)
open PlacementMarketInit (blank)
open PlaceIndex (market count start)
variable {b : Book} {s t u v : SvmState} {target margin record listing : Ptr}
    {i : Nat} {mid : UInt32}

/-- The selected position always occupies exactly 96 bytes. The new
row has a fresh generation and no carried exposure or reservations. -/
def raw (b : Book) (target : Ptr) (mid : UInt32) :=
  if target = 16 then blank mid else (b.m.data.drop (start target.toNat)).take 96

theorem key (h : Input b s margin record listing target mid) :
    Wire.read (raw b target mid) 0 4 = mid.toNat := by
  rw [raw]
  split
  · have len : (Wire.put (List.replicate 96 0) 0 (encode 4 mid.toNat)).length = 96 := by
      rw [(Wire.overwrite _ _ _ (by rw [Wire.width,List.length_replicate];decide)).1,
        List.length_replicate]
    rw [blank,Wire.disjoint64 _ _ _ (by rw [len];decide) _ _ (.inl (by decide)),
      Wire.read_put _ _ _ _ (by rw [List.length_replicate];decide) mid.toNat_lt]
  · rename_i ne
    rcases h.selected with miss | hit
    · exact (ne (UInt64.toNat_inj.mp miss.1)).elim
    · simp only [Wire.read,List.drop_zero,List.take_take,show min 4 96 = 4 by decide]
      exact hit.2.1

theorem original (h : Room b.p) (im : BytesAt t b.p b.m.data) (size : b.m.data.length = 1698)
    (cap : i < 16) :
    let bytes := (b.m.data.drop (start i)).take 96
    BytesAt t (slot b.p i) bytes ∧ bytes.length = 96 := by
  intro bytes
  have pos := h.pos i (by omega)
  have top := h.high
  have len : bytes.length = 96 := by
    unfold bytes start
    rw [List.length_take,List.length_drop,size];omega
  have eq : slot b.p i = b.p + UInt64.ofNat (start i) := by
    rw [slot,PlacementInsert.ptr,start,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc];rfl
  refine ⟨⟨by rw [len];omega,?_⟩,len⟩
  intro j lt
  rw [eq,UInt64.add_assoc,← UInt64.ofNat_add,
    im.data _ (by rw [len] at lt;unfold start;omega)]
  unfold bytes
  rw [List.getElem_take,List.getElem_drop]

theorem before (h : Input b s margin record listing target mid)
    (done : PlacementCrossPrefix.Built b target s (count b.m) t)
    (sel : PlacementCrossFinish.Index b target mid t u i)
    (canInsert : target ≠ 16 ∨ count b.m < 16) :
    BytesAt u (slot b.p i) (raw b target mid) ∧ (raw b target mid).length = 96 := by
  have choice := sel.selected
  have small := sel.small
  rw [raw]
  split
  · rename_i missing
    rw [ite_eq_left missing] at choice
    obtain ⟨x,y,z,_,row,tail,size⟩ := choice.2.result
    have high := canInsert.resolve_left (fun n => n missing)
    have a := h.room.pos i (by omega)
    have c := h.room.pos (count b.m+1) (by omega)
    have d : (b.p+150).toNat = b.p.toNat+150 :=
      u64_add_ofNat_toNat_noWrap (k:=150) (by have := h.room.high;omega)
    have le := choice.1.1
    exact ⟨size.keep (tail.keep row.write.data (.inr (by rw [row.len];omega))) (.inl (by omega)),row.len⟩
  · rename_i present
    rw [ite_eq_right present] at choice
    obtain ⟨rfl,rfl⟩ := choice
    exact original h.room done.current.site.margin done.current.site.size small

theorem selected (h : Input b s margin record listing target mid)
    (out : Output b s v target mid i) (canInsert : target ≠ 16 ∨ count b.m < 16) :
    BytesAt v (slot b.p i) (raw b target mid) ∧ (raw b target mid).length = 96 := by
  obtain ⟨t,u,done,sel,rfl⟩ := out.history
  obtain ⟨im,len⟩ := before h done sel canInsert
  have a := h.room.pos i (Nat.le_of_lt sel.small)
  have hi := h.init.high
  have low := h.room.low
  have c : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  exact ⟨(FundChunk.word u (b.ctx+80) (UInt64.ofNat i) (by omega)).keep im (.inl (by omega)),len⟩

end Program.PlacementCrossSelected
