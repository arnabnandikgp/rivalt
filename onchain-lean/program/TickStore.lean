import TickCounter

namespace Program.TickStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickAdjust TickCounter

/-! Counters, occupancy and wide arithmetic compose to one cell write.
The entry generation may already have been advanced by the caller. -/
def applyPage (a p m atWhole off : Ptr) (count : UInt32) (whole : Ptr)
    (add clear : Bool) : SolanaM Unit := do
  update a p atWhole off count whole add clear
  applyChange add p m

structure Plan (s : SvmState) (a m : Ptr) (i : Nat) (raw : Raw) (c d : Venue.Tick.Cell)
    (x : Venue.Tick.Member) (count : UInt32) (whole : Ptr) (add clear : Bool) : Prop where
  layout : Layout a i
  sep : m.toNat+83 ≤ a.toNat
  bits : (s.readU64 (a+33)).toNat = Wire.read raw.data 33 8
  cell : Words s (ptr a i) c
  member : TickMemberActive.Fields s m x
  gen : (s.readU64 (ptr a i+4)).toNat = d.generation
  num : count.toNat = d.count
  units : whole.toNat = (d.whole%2^64).toNat
  set : add = true → d.count ≠ 0
  reset : add = false → (clear = true ↔ d.count = 0)
  keep : add = false → clear = false → (Wire.read raw.data 33 8).testBit i = true
  qty : delta add c.q x.q = d.q
  wt : delta add c.weight x.weight = d.weight
  cash : delta add c.cash x.cash = d.cash

theorem written {s : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {c d : Venue.Tick.Cell}
    {x : Venue.Tick.Member} {count : UInt32} {whole : Ptr} {add clear : Bool}
    (h : Plan s a m i raw c d x count whole add clear) :
    ∃ u, applyPage a (ptr a i) m (wholeAt a i) (UInt64.ofNat i) count whole add clear s = .ok () u ∧
      Writes s u a i raw d ∧ u.stackSp = s.stackSp := by
  obtain ⟨mask,slot,word,cap,off⟩ := h.layout
  have sep := h.sep
  obtain ⟨t,op,first⟩ := TickCounter.run h.layout s count whole add clear
  obtain ⟨mem,coeffs,gen⟩ := TickCounter.fields h.layout first sep h.member h.cell
  obtain ⟨u,run,last,q,w,b⟩ := TickAdjust.run add coeffs mem (by omega) (by omega)
  rw [h.qty] at q
  rw [h.wt] at w
  rw [h.cash] at b
  have j : (ptr a i+4).toNat = (ptr a i).toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  have same (p : Ptr) (lim : p.toNat+8 ≤ 2^64) (out : p.toNat+8 ≤ (ptr a i).toNat+12 ∨
      (ptr a i).toNat+60 ≤ p.toNat) : u.readU64 p = t.readU64 p :=
    MemBytes.readU64_of_mem_eq lim (fun y lo hi => last.keep y (by omega))
  refine ⟨u,?_,⟨?_,?_,?_,q,w,b,?_,?_,last.trace.trans first.trace⟩,
    last.level.trans first.level⟩
  · rw [applyPage,CollectSequence.bind op,run]
  · rw [same _ (by omega) (by omega),first.mask]
    exact TickMaskWrite.mask h.bits off d add clear h.set h.reset h.keep
  · have num : u.readU32 (ptr a i) = t.readU32 (ptr a i) :=
      MemBytes.readU32_of_mem_eq (by omega) (fun y _ hi => last.keep y (by omega))
    rw [num,first.count,h.num]
  · rw [same _ (by omega) (by omega),gen,h.gen]
  · rw [same _ (by omega) (by omega),first.funds,h.units]
  · rintro y ⟨outMask,outSlot,outWhole⟩
    unfold inSpanNat at outSlot
    exact (last.keep y (by omega)).trans (first.keep y ⟨outMask,by unfold inSpanNat;omega,outWhole⟩)

end Program.TickStore
