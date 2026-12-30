import TickTransit

namespace Program.TickDispatch
open LeanSVM LeanSVM.Verify Venue OwnerImage TickPath TickHandoff

/-! The cap is read after the debit. Derive its value from a disjoint
layout word in the original state. -/
def copy (ctx r : Ptr) := memcpy (r+81) (ctx+328) 27

structure Input (s : SvmState) (ctx layout cap : Ptr) (a b : Site) : Prop where
  pair : Pair s a b (ctx+240) (ctx+328)
  tag : s.readU8 (ctx+328) = 1
  fromPtr : s.readU64 (ctx+416) = a.p
  toPtr : s.readU64 (ctx+424) = b.p
  fromRoom : 17179869184 ≤ a.p.toNat ∧ a.p.toNat + 4393 < 2^64
  toRoom : 17179869184 ≤ b.p.toNat ∧ b.p.toNat + 4393 < 2^64
  value : s.readU64 (layout+56) = cap
  low : s.stackSp.toNat ≤ (layout+56).toNat
  high : (layout+56).toNat+8 ≤ a.p.toNat

variable {s t u : SvmState} {ctx r layout cap : Ptr} {a b : Site}

theorem skip (no : s.readU8 (ctx+328) ≠ 1) (layout r : Ptr) :
    Tick.migrate ctx layout r s = copy ctx r s := by
  rw [Tick.migrate,CollectSequence.bind (show loadU8 (ctx+328) 0 s = .ok (s.readU8 (ctx+328)) s by
    simp only [loadU8,rawLoadU8,UInt64.add_zero]),ite_eq_right (mt beq_iff_eq.mp no)]
  rfl

theorem limit (h : Input s ctx layout cap a b) (op : Tick.depart a.p (ctx+240) s = .ok () t) :
    loadU64 layout 56 t = .ok cap t := by
  obtain ⟨_,_,post⟩ := TickDeparture.receipt h.pair.old op
  have lay := TickCounter.layout h.pair.old.data h.pair.old.size h.pair.old.off
  have high := h.high
  have low := h.low
  have top := lay.endAt
  exact (loadU64_ok_iff ..).mpr ⟨h.value.symm.trans
    (MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega)))).symm,rfl⟩

theorem route (h : Input s ctx layout cap a b) (r : Ptr) :
    Tick.migrate ctx layout r s =
      (Tick.depart a.p (ctx+240) >>= fun _ =>
        loadU64 layout 56 >>= fun k =>
          Tick.arrive b.p (ctx+328) k (stay a b) >>= fun _ => copy ctx r) s := by
  have head : loadU8 (ctx+328) 0 s = .ok 1 s := by
    simp only [loadU8,rawLoadU8,UInt64.add_zero,h.tag]
  have x : loadU8 (ctx+240) 10 s = .ok (UInt8.ofNat a.loc.offset) s := by rw [← h.pair.old.index];rfl
  have y : loadU8 (ctx+328) 10 s = .ok (UInt8.ofNat b.loc.offset) s := by rw [← h.pair.dest.index];rfl
  have src : loadU64 ctx 416 s = .ok a.p s := by rw [← h.fromPtr];rfl
  have dst : loadU64 ctx 424 s = .ok b.p s := by rw [← h.toPtr];rfl
  rw [Tick.migrate,CollectSequence.bind head,ite_eq_left (by decide),
    CollectSequence.bind src,CollectSequence.bind (inputAddr_ok (room := 4393) h.fromRoom.1 h.fromRoom.2 s),
    CollectSequence.bind dst,CollectSequence.bind (inputAddr_ok (room := 4393) h.toRoom.1 h.toRoom.2 s),
    CollectSequence.bind x,CollectSequence.bind y,test h.pair.pages h.pair.old.off h.pair.dest.off]
  rfl

theorem indexed (h : Input s ctx layout cap a b) :
    Tick.migrate ctx layout r s = .ok () u ↔
      ∃ t, TickTransit.run a b (ctx+240) (ctx+328) cap s = .ok () t ∧ copy ctx r t = .ok () u := by
  rw [route h,bind_ok_iff]
  constructor
  · rintro ⟨⟨⟩,v,leave,op⟩
    rw [CollectSequence.bind (limit h leave),bind_ok_iff] at op
    obtain ⟨⟨⟩,t,enter,last⟩ := op
    exact ⟨t,(bind_ok_iff ..).mpr ⟨(),v,leave,enter⟩,last⟩
  · rintro ⟨t,op,last⟩
    obtain ⟨⟨⟩,v,leave,enter⟩ := (bind_ok_iff ..).mp op
    exact ⟨(),v,leave,by rw [CollectSequence.bind (limit h leave),CollectSequence.bind enter];exact last⟩

end Program.TickDispatch
